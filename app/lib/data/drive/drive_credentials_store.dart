import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

/// Abstracción mínima sobre almacenamiento seguro para facilitar inyección
/// en pruebas unitarias sin canales nativos y cifrado real en producción.
abstract interface class SecureKeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Almacén cifrado local en archivo (`0600`, Encrypt-then-MAC con SHA-256 CTR
/// + HMAC-SHA256) pensado como alternativa persistente cuando el escritorio
/// Linux no cuenta con KWallet ni `gnome-keyring` (`org.freedesktop.secrets`).
/// Jamás guarda credenciales en texto plano ni dentro de `inventario.db`.
class EncryptedLocalVaultStore implements SecureKeyValueStore {
  EncryptedLocalVaultStore({
    required this.directoryPath,
    this.machineSaltOverride,
  });

  final String directoryPath;
  final String? machineSaltOverride;

  static const String _kFormatPrefix = 'bhvault1:';
  static const int _kIvLen = 16;
  static const int _kMacLen = 32;

  String get vaultFilePath => p.join(directoryPath, '.credentials.vault');
  String get keyFilePath => p.join(directoryPath, '.vault.key');

  Map<String, String>? _cache;
  ({Uint8List encKey, Uint8List macKey})? _derivedKeys;

  static Future<void> _restrictPosixPermissions(String path) async {
    if (Platform.isWindows) return;
    try {
      await Process.run('chmod', ['600', path]);
    } catch (_) {
      // Mejor esfuerzo si chmod no está disponible en el entorno de pruebas.
    }
  }

  String _readMachineFingerprint() {
    if (machineSaltOverride != null) return machineSaltOverride!;
    for (final candidate in const ['/etc/machine-id', '/var/lib/dbus/machine-id']) {
      try {
        final f = File(candidate);
        if (f.existsSync()) {
          final txt = f.readAsStringSync().trim();
          if (txt.isNotEmpty) return txt;
        }
      } catch (_) {}
    }
    return Platform.localHostname;
  }

  Future<({Uint8List encKey, Uint8List macKey})> _loadOrCreateKeys() async {
    if (_derivedKeys != null) return _derivedKeys!;
    await Directory(directoryPath).create(recursive: true);

    final kf = File(keyFilePath);
    Uint8List masterKey;
    if (await kf.exists()) {
      final raw = (await kf.readAsString()).trim();
      final decoded = base64Decode(raw);
      if (decoded.length == 32) {
        masterKey = Uint8List.fromList(decoded);
      } else {
        masterKey = _generateRandomBytes(32);
        await _writeRestrictedFile(keyFilePath, base64Encode(masterKey));
      }
    } else {
      masterKey = _generateRandomBytes(32);
      await _writeRestrictedFile(keyFilePath, base64Encode(masterKey));
    }

    final saltBytes = utf8.encode(
      'boxhome-local-vault-v1:${_readMachineFingerprint()}',
    );
    final encKey = Uint8List.fromList(
      Hmac(sha256, masterKey).convert([...saltBytes, 0x01]).bytes,
    );
    final macKey = Uint8List.fromList(
      Hmac(sha256, masterKey).convert([...saltBytes, 0x02]).bytes,
    );
    _derivedKeys = (encKey: encKey, macKey: macKey);
    return _derivedKeys!;
  }

  static Uint8List _generateRandomBytes(int length) {
    final rng = Random.secure();
    final out = Uint8List(length);
    for (var i = 0; i < length; i++) {
      out[i] = rng.nextInt(256);
    }
    return out;
  }

  static Uint8List _xorCtrKeystream(
    Uint8List input,
    Uint8List encKey,
    Uint8List iv,
  ) {
    final out = Uint8List(input.length);
    var offset = 0;
    var counter = 0;
    while (offset < input.length) {
      final counterBytes = Uint8List(4)
        ..[0] = (counter >> 24) & 0xFF
        ..[1] = (counter >> 16) & 0xFF
        ..[2] = (counter >> 8) & 0xFF
        ..[3] = counter & 0xFF;
      final block = Hmac(sha256, encKey).convert([...iv, ...counterBytes]).bytes;
      for (var i = 0; i < block.length && offset < input.length; i++, offset++) {
        out[offset] = input[offset] ^ block[i];
      }
      counter++;
    }
    return out;
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  Future<void> _writeRestrictedFile(String targetPath, String content) async {
    final tmpPath = '$targetPath.tmp';
    final tmp = File(tmpPath);
    await tmp.writeAsString(content, flush: true);
    await _restrictPosixPermissions(tmpPath);
    await tmp.rename(targetPath);
    await _restrictPosixPermissions(targetPath);
  }

  Future<Map<String, String>> _loadMap() async {
    if (_cache != null) return _cache!;
    final vf = File(vaultFilePath);
    if (!await vf.exists()) {
      _cache = <String, String>{};
      return _cache!;
    }
    try {
      final raw = (await vf.readAsString()).trim();
      if (!raw.startsWith(_kFormatPrefix)) {
        _cache = <String, String>{};
        return _cache!;
      }
      final payload = base64Decode(raw.substring(_kFormatPrefix.length));
      if (payload.length < _kIvLen + _kMacLen) {
        _cache = <String, String>{};
        return _cache!;
      }
      final iv = Uint8List.sublistView(payload, 0, _kIvLen);
      final cipher = Uint8List.sublistView(
        payload,
        _kIvLen,
        payload.length - _kMacLen,
      );
      final mac = Uint8List.sublistView(payload, payload.length - _kMacLen);

      final keys = await _loadOrCreateKeys();
      final expectedMac = Hmac(sha256, keys.macKey).convert([...iv, ...cipher]).bytes;
      if (!_constantTimeEquals(mac, expectedMac)) {
        _cache = <String, String>{};
        return _cache!;
      }

      final plainBytes = _xorCtrKeystream(cipher, keys.encKey, iv);
      final decoded = jsonDecode(utf8.decode(plainBytes));
      if (decoded is Map<String, dynamic>) {
        _cache = decoded.map((k, v) => MapEntry(k, v.toString()));
        return _cache!;
      }
    } catch (_) {
      // Si el archivo fue manipulado o la clave cambió, arrancamos limpio.
    }
    _cache = <String, String>{};
    return _cache!;
  }

  Future<void> _persistMap(Map<String, String> data) async {
    final keys = await _loadOrCreateKeys();
    final plainBytes = Uint8List.fromList(utf8.encode(jsonEncode(data)));
    final iv = _generateRandomBytes(_kIvLen);
    final cipher = _xorCtrKeystream(plainBytes, keys.encKey, iv);
    final mac = Hmac(sha256, keys.macKey).convert([...iv, ...cipher]).bytes;

    final combined = Uint8List(iv.length + cipher.length + mac.length)
      ..setRange(0, iv.length, iv)
      ..setRange(iv.length, iv.length + cipher.length, cipher)
      ..setRange(iv.length + cipher.length, iv.length + cipher.length + mac.length, mac);

    await _writeRestrictedFile(
      vaultFilePath,
      '$_kFormatPrefix${base64Encode(combined)}',
    );
  }

  @override
  Future<String?> read(String key) async {
    final map = await _loadMap();
    return map[key];
  }

  @override
  Future<void> write(String key, String value) async {
    final map = await _loadMap();
    map[key] = value;
    await _persistMap(map);
  }

  @override
  Future<void> delete(String key) async {
    final map = await _loadMap();
    if (!map.containsKey(key)) return;
    map.remove(key);
    await _persistMap(map);
  }
}

class FlutterSecureKeyValueStore implements SecureKeyValueStore {
  FlutterSecureKeyValueStore([
    this._storage = const FlutterSecureStorage(),
    this._persistentFallback,
  ]);

  final FlutterSecureStorage _storage;
  final SecureKeyValueStore? _persistentFallback;
  final Map<String, String> _ephemeralFallback = {};
  bool _nativeUnavailable = false;
  bool _usingEphemeralFallback = false;
  String? _lastNativeError;

  /// `true` si el llavero del sistema falló y tampoco hubo bóveda local en disco
  /// (las credenciales viven solo en memoria de sesión).
  bool get isUsingEphemeralFallback => _usingEphemeralFallback;

  /// `true` si las credenciales persisten en la bóveda local cifrada en archivo
  /// porque `org.freedesktop.secrets` (KWallet / `gnome-keyring`) no está activo.
  bool get isUsingEncryptedVaultFallback =>
      _nativeUnavailable && !_usingEphemeralFallback && _persistentFallback != null;

  /// Último detalle técnico si el almacenamiento seguro nativo falló.
  String? get lastNativeError => _lastNativeError;

  Future<T> _runFallback<T>(
    Future<T> Function(SecureKeyValueStore store) persistentCall,
    T Function() memoryCall,
  ) async {
    if (!_usingEphemeralFallback && _persistentFallback != null) {
      try {
        return await persistentCall(_persistentFallback);
      } catch (e) {
        _usingEphemeralFallback = true;
        _lastNativeError = e.toString();
      }
    } else {
      _usingEphemeralFallback = true;
    }
    return memoryCall();
  }

  Future<T> _runWithFallback<T>(
    Future<T> Function() nativeCall,
    Future<T> Function(SecureKeyValueStore store) persistentCall,
    T Function() memoryCall,
  ) async {
    if (_nativeUnavailable) {
      return _runFallback(persistentCall, memoryCall);
    }
    try {
      return await nativeCall();
    } on PlatformException catch (e) {
      _nativeUnavailable = true;
      _lastNativeError = e.message ?? e.code;
      return _runFallback(persistentCall, memoryCall);
    } on MissingPluginException catch (e) {
      _nativeUnavailable = true;
      _lastNativeError = e.message ?? 'MissingPluginException';
      return _runFallback(persistentCall, memoryCall);
    }
  }

  @override
  Future<String?> read(String key) => _runWithFallback(
        () => _storage.read(key: key),
        (store) => store.read(key),
        () => _ephemeralFallback[key],
      );

  @override
  Future<void> write(String key, String value) => _runWithFallback(
        () => _storage.write(key: key, value: value),
        (store) => store.write(key, value),
        () => _ephemeralFallback[key] = value,
      );

  @override
  Future<void> delete(String key) => _runWithFallback(
        () => _storage.delete(key: key),
        (store) => store.delete(key),
        () => _ephemeralFallback.remove(key),
      );
}

class InMemorySecureKeyValueStore implements SecureKeyValueStore {
  final Map<String, String> _map = {};

  @override
  Future<String?> read(String key) async => _map[key];

  @override
  Future<void> write(String key, String value) async {
    _map[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _map.remove(key);
  }
}

class OAuthClientConfig {
  const OAuthClientConfig({
    this.desktopClientId = const String.fromEnvironment(
      'BOXHOME_DESKTOP_CLIENT_ID',
    ),
    this.desktopClientSecret = const String.fromEnvironment(
      'BOXHOME_DESKTOP_CLIENT_SECRET',
    ),
    this.androidClientId = const String.fromEnvironment(
      'BOXHOME_ANDROID_CLIENT_ID',
    ),
    this.webClientId = const String.fromEnvironment('BOXHOME_WEB_CLIENT_ID'),
    this.pickerApiKey = const String.fromEnvironment('BOXHOME_PICKER_API_KEY'),
    this.pickerAppId = const String.fromEnvironment('BOXHOME_PICKER_APP_ID'),
  });

  final String desktopClientId;
  final String desktopClientSecret;
  final String androidClientId;
  final String webClientId;
  final String pickerApiKey;
  final String pickerAppId;

  bool get hasDesktopClient => desktopClientId.trim().isNotEmpty;
  bool get hasAndroidClient => androidClientId.trim().isNotEmpty;
  bool get hasPickerConfig => pickerApiKey.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
    'desktopClientId': desktopClientId,
    'desktopClientSecret': desktopClientSecret,
    'androidClientId': androidClientId,
    'webClientId': webClientId,
    'pickerApiKey': pickerApiKey,
    'pickerAppId': pickerAppId,
  };

  factory OAuthClientConfig.fromJson(Map<String, dynamic> json) {
    const defaults = OAuthClientConfig();
    String pick(String key, String fallback) {
      final v = (json[key] as String?)?.trim() ?? '';
      return v.isNotEmpty ? v : fallback;
    }

    return OAuthClientConfig(
      desktopClientId: pick('desktopClientId', defaults.desktopClientId),
      desktopClientSecret: pick(
        'desktopClientSecret',
        defaults.desktopClientSecret,
      ),
      androidClientId: pick('androidClientId', defaults.androidClientId),
      webClientId: pick('webClientId', defaults.webClientId),
      pickerApiKey: pick('pickerApiKey', defaults.pickerApiKey),
      pickerAppId: pick('pickerAppId', defaults.pickerAppId),
    );
  }

  /// Extrae el número de proyecto GCP (prefijo numérico de `client_id`,
  /// p. ej. `757875529688` en `757875529688-xxxx.apps.googleusercontent.com`).
  static String? extractProjectNumberFromClientId(String clientId) {
    final trimmed = clientId.trim();
    final dashIdx = trimmed.indexOf('-');
    if (dashIdx <= 0) return null;
    final prefix = trimmed.substring(0, dashIdx);
    return RegExp(r'^\d{6,}$').hasMatch(prefix) ? prefix : null;
  }

  /// Importa un archivo JSON descargado de Google Cloud Console
  /// (`client_secret_*.json`, bloque `"installed"` o `"web"`, o formato plano
  /// de BoxHome) fusionándolo sobre [base] sin perder los campos ya cargados.
  static GoogleOAuthJsonImportResult importFromGoogleJson(
    String rawJson, {
    OAuthClientConfig base = const OAuthClientConfig(),
  }) {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException {
      throw const FormatException(
        'El archivo seleccionado no contiene un JSON válido.',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException(
        'El archivo JSON debe contener un objeto de credenciales de Google Cloud Console.',
      );
    }

    String str(Map<String, dynamic> m, String k) =>
        (m[k] is String ? (m[k] as String).trim() : '');

    final installed = decoded['installed'];
    final web = decoded['web'];

    if (installed is Map<String, dynamic>) {
      final clientId = str(installed, 'client_id');
      final clientSecret = str(installed, 'client_secret');
      final projectId = str(installed, 'project_id');
      if (clientId.isEmpty) {
        throw const FormatException(
          'El bloque "installed" no contiene un campo "client_id".',
        );
      }
      final redirects = (installed['redirect_uris'] is List)
          ? (installed['redirect_uris'] as List)
                .whereType<String>()
                .map((e) => e.toLowerCase())
                .toList()
          : const <String>[];
      final hasLoopbackRedirect = redirects.any(
        (u) =>
            u.contains('localhost') ||
            u.contains('127.0.0.1') ||
            u.contains('urn:ietf:wg:oauth:2.0:oob'),
      );
      final isAndroidClient = clientSecret.isEmpty && !hasLoopbackRedirect;

      final inferredAppId = base.pickerAppId.trim().isNotEmpty
          ? base.pickerAppId.trim()
          : (extractProjectNumberFromClientId(clientId) ?? '');

      if (isAndroidClient) {
        final merged = OAuthClientConfig(
          desktopClientId: base.desktopClientId,
          desktopClientSecret: base.desktopClientSecret,
          androidClientId: clientId,
          webClientId: base.webClientId,
          pickerApiKey: base.pickerApiKey,
          pickerAppId: inferredAppId,
        );
        return GoogleOAuthJsonImportResult(
          config: merged,
          detectedType: 'android',
          projectId: projectId.isEmpty ? null : projectId,
          summaryMessage:
              'Cliente Android importado${projectId.isNotEmpty ? ' ($projectId)' : ''}. Revisá los campos y guardá.',
        );
      }

      final merged = OAuthClientConfig(
        desktopClientId: clientId,
        desktopClientSecret: clientSecret.isNotEmpty
            ? clientSecret
            : base.desktopClientSecret,
        androidClientId: base.androidClientId,
        webClientId: base.webClientId,
        pickerApiKey: base.pickerApiKey,
        pickerAppId: inferredAppId,
      );
      final loadedParts = <String>[
        'Client ID Escritorio',
        if (clientSecret.isNotEmpty) 'Client Secret',
        if (base.pickerAppId.trim().isEmpty && inferredAppId.isNotEmpty)
          'App ID ($inferredAppId)',
      ];
      return GoogleOAuthJsonImportResult(
        config: merged,
        detectedType: 'desktop',
        projectId: projectId.isEmpty ? null : projectId,
        summaryMessage:
            'Cliente de Escritorio importado${projectId.isNotEmpty ? ' ($projectId)' : ''}: ${loadedParts.join(', ')}.',
      );
    }

    if (web is Map<String, dynamic>) {
      final clientId = str(web, 'client_id');
      final projectId = str(web, 'project_id');
      if (clientId.isEmpty) {
        throw const FormatException(
          'El bloque "web" no contiene un campo "client_id".',
        );
      }
      final inferredAppId = base.pickerAppId.trim().isNotEmpty
          ? base.pickerAppId.trim()
          : (extractProjectNumberFromClientId(clientId) ?? '');
      final merged = OAuthClientConfig(
        desktopClientId: base.desktopClientId,
        desktopClientSecret: base.desktopClientSecret,
        androidClientId: base.androidClientId,
        webClientId: clientId,
        pickerApiKey: base.pickerApiKey,
        pickerAppId: inferredAppId,
      );
      return GoogleOAuthJsonImportResult(
        config: merged,
        detectedType: 'web',
        projectId: projectId.isEmpty ? null : projectId,
        summaryMessage:
            'Cliente Web (Google Picker) importado${projectId.isNotEmpty ? ' ($projectId)' : ''}. Revisá los campos y guardá.',
      );
    }

    // Formato plano (claves directas de BoxHome o client_id/client_secret sueltos)
    final flatDesktopId = str(decoded, 'desktopClientId').isNotEmpty
        ? str(decoded, 'desktopClientId')
        : str(decoded, 'client_id');
    final flatDesktopSecret = str(decoded, 'desktopClientSecret').isNotEmpty
        ? str(decoded, 'desktopClientSecret')
        : str(decoded, 'client_secret');
    final flatAndroidId = str(decoded, 'androidClientId');
    final flatWebId = str(decoded, 'webClientId');
    final flatPickerKey = str(decoded, 'pickerApiKey');
    final flatPickerApp = str(decoded, 'pickerAppId');

    if (flatDesktopId.isEmpty &&
        flatAndroidId.isEmpty &&
        flatWebId.isEmpty &&
        flatPickerKey.isEmpty) {
      throw const FormatException(
        'El JSON no contiene un bloque "installed"/"web" ni un "client_id" de Google Cloud Console.',
      );
    }

    final anyClientId = flatDesktopId.isNotEmpty
        ? flatDesktopId
        : (flatWebId.isNotEmpty ? flatWebId : flatAndroidId);
    final inferredAppId = flatPickerApp.isNotEmpty
        ? flatPickerApp
        : (base.pickerAppId.trim().isNotEmpty
              ? base.pickerAppId.trim()
              : (extractProjectNumberFromClientId(anyClientId) ?? ''));

    final merged = OAuthClientConfig(
      desktopClientId: flatDesktopId.isNotEmpty
          ? flatDesktopId
          : base.desktopClientId,
      desktopClientSecret: flatDesktopSecret.isNotEmpty
          ? flatDesktopSecret
          : base.desktopClientSecret,
      androidClientId: flatAndroidId.isNotEmpty
          ? flatAndroidId
          : base.androidClientId,
      webClientId: flatWebId.isNotEmpty ? flatWebId : base.webClientId,
      pickerApiKey: flatPickerKey.isNotEmpty
          ? flatPickerKey
          : base.pickerApiKey,
      pickerAppId: inferredAppId,
    );
    return GoogleOAuthJsonImportResult(
      config: merged,
      detectedType: 'custom',
      projectId: null,
      summaryMessage:
          'Credenciales importadas desde el archivo JSON. Revisá los campos y guardá.',
    );
  }
}

class GoogleOAuthJsonImportResult {
  const GoogleOAuthJsonImportResult({
    required this.config,
    required this.detectedType,
    required this.projectId,
    required this.summaryMessage,
  });

  final OAuthClientConfig config;
  final String detectedType;
  final String? projectId;
  final String summaryMessage;
}

class OAuthSessionTokens {
  const OAuthSessionTokens({
    required this.accessToken,
    this.refreshToken,
    required this.expiresAtUtc,
    this.accountEmail,
    required this.scope,
  });

  final String accessToken;
  final String? refreshToken;
  final DateTime expiresAtUtc;
  final String? accountEmail;
  final String scope;

  bool isExpiredAt(DateTime nowUtc) =>
      !nowUtc.add(const Duration(seconds: 60)).isBefore(expiresAtUtc);

  Map<String, dynamic> toJson() => {
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'expiresAtUtc': expiresAtUtc.toUtc().toIso8601String(),
    'accountEmail': accountEmail,
    'scope': scope,
  };

  factory OAuthSessionTokens.fromJson(Map<String, dynamic> json) {
    return OAuthSessionTokens(
      accessToken: json['accessToken']! as String,
      refreshToken: json['refreshToken'] as String?,
      expiresAtUtc: DateTime.parse(json['expiresAtUtc']! as String).toUtc(),
      accountEmail: json['accountEmail'] as String?,
      scope: (json['scope'] as String?) ?? '',
    );
  }
}

/// Vínculo persistente de los `fileId` únicos dentro de la carpeta compartida
/// en Google Drive (`inventario.db`, `inventario.db.lock`, `/fotos/` y `.bak`).
class DriveInventoryBinding {
  const DriveInventoryBinding({
    required this.folderId,
    required this.folderName,
    required this.dbFileId,
    required this.lockFileId,
    required this.fotosFolderId,
    this.backupFileId,
    this.lastKnownDbEtag,
    this.lastKnownLockEtag,
    this.lastSyncAtIso,
    this.readOnly = false,
  });

  final String folderId;
  final String folderName;
  final String dbFileId;
  final String lockFileId;
  final String fotosFolderId;
  final String? backupFileId;
  final String? lastKnownDbEtag;
  final String? lastKnownLockEtag;
  final String? lastSyncAtIso;
  final bool readOnly;

  DriveInventoryBinding copyWith({
    String? folderName,
    String? dbFileId,
    String? lockFileId,
    String? fotosFolderId,
    String? backupFileId,
    String? lastKnownDbEtag,
    String? lastKnownLockEtag,
    String? lastSyncAtIso,
    bool? readOnly,
  }) {
    return DriveInventoryBinding(
      folderId: folderId,
      folderName: folderName ?? this.folderName,
      dbFileId: dbFileId ?? this.dbFileId,
      lockFileId: lockFileId ?? this.lockFileId,
      fotosFolderId: fotosFolderId ?? this.fotosFolderId,
      backupFileId: backupFileId ?? this.backupFileId,
      lastKnownDbEtag: lastKnownDbEtag ?? this.lastKnownDbEtag,
      lastKnownLockEtag: lastKnownLockEtag ?? this.lastKnownLockEtag,
      lastSyncAtIso: lastSyncAtIso ?? this.lastSyncAtIso,
      readOnly: readOnly ?? this.readOnly,
    );
  }

  Map<String, dynamic> toJson() => {
    'folderId': folderId,
    'folderName': folderName,
    'dbFileId': dbFileId,
    'lockFileId': lockFileId,
    'fotosFolderId': fotosFolderId,
    'backupFileId': backupFileId,
    'lastKnownDbEtag': lastKnownDbEtag,
    'lastKnownLockEtag': lastKnownLockEtag,
    'lastSyncAtIso': lastSyncAtIso,
    'readOnly': readOnly,
  };

  factory DriveInventoryBinding.fromJson(Map<String, dynamic> json) {
    return DriveInventoryBinding(
      folderId: json['folderId']! as String,
      folderName: (json['folderName'] as String?) ?? 'Inventario BoxHome',
      dbFileId: json['dbFileId']! as String,
      lockFileId: json['lockFileId']! as String,
      fotosFolderId: json['fotosFolderId']! as String,
      backupFileId: json['backupFileId'] as String?,
      lastKnownDbEtag: json['lastKnownDbEtag'] as String?,
      lastKnownLockEtag: json['lastKnownLockEtag'] as String?,
      lastSyncAtIso: json['lastSyncAtIso'] as String?,
      readOnly: (json['readOnly'] as bool?) ?? false,
    );
  }
}

/// Apariencia de la interfaz elegida en **Compartir y Ajustes**.
enum BoxHomeAppearance {
  /// Sigue el brillo del sistema operativo (valor por defecto).
  system,

  /// Fuerza el tema claro.
  light,

  /// Fuerza el tema oscuro (`colors.dark` de `branding/tokens.json`).
  dark;

  static BoxHomeAppearance fromName(String? name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return BoxHomeAppearance.system;
  }
}

/// Preferencias ergonómicas de interfaz tipo navegador web (`RNF-06`):
/// - `uiScale`: factor de zoom (`0.8` a `1.5`, por defecto `1.0`).
/// - `showBrowserToolbar`: oculta por defecto (`false`) los botones `← → ↻`
///   en la barra superior para mantenerla limpia.
/// - `appearance`: tema claro, oscuro o según el sistema (por defecto).
/// - `onboardingSeen`: si ya se vio (o se omitió) la introducción inicial.
class BrowserUxPreferences {
  const BrowserUxPreferences({
    this.uiScale = 1.0,
    this.showBrowserToolbar = false,
    this.appearance = BoxHomeAppearance.system,
    this.onboardingSeen = false,
    this.checkForUpdates = true,
    this.dismissedUpdateVersion,
  });

  final double uiScale;
  final bool showBrowserToolbar;
  final BoxHomeAppearance appearance;
  final bool onboardingSeen;

  /// Consultar GitHub Releases al abrir la app para avisar de versiones nuevas.
  final bool checkForUpdates;

  /// Versión cuyo aviso se cerró: no se vuelve a mostrar hasta que salga otra.
  final String? dismissedUpdateVersion;

  BrowserUxPreferences copyWith({
    double? uiScale,
    bool? showBrowserToolbar,
    BoxHomeAppearance? appearance,
    bool? onboardingSeen,
    bool? checkForUpdates,
    String? dismissedUpdateVersion,
  }) {
    return BrowserUxPreferences(
      uiScale: uiScale ?? this.uiScale,
      showBrowserToolbar: showBrowserToolbar ?? this.showBrowserToolbar,
      appearance: appearance ?? this.appearance,
      onboardingSeen: onboardingSeen ?? this.onboardingSeen,
      checkForUpdates: checkForUpdates ?? this.checkForUpdates,
      dismissedUpdateVersion:
          dismissedUpdateVersion ?? this.dismissedUpdateVersion,
    );
  }

  Map<String, dynamic> toJson() => {
    'uiScale': uiScale,
    'showBrowserToolbar': showBrowserToolbar,
    'appearance': appearance.name,
    'onboardingSeen': onboardingSeen,
    'checkForUpdates': checkForUpdates,
    'dismissedUpdateVersion': ?dismissedUpdateVersion,
  };

  factory BrowserUxPreferences.fromJson(Map<String, dynamic> json) {
    final rawScale = (json['uiScale'] as num?)?.toDouble() ?? 1.0;
    final clamped = (rawScale.clamp(0.8, 1.5) * 100).round() / 100.0;
    return BrowserUxPreferences(
      uiScale: clamped,
      showBrowserToolbar: (json['showBrowserToolbar'] as bool?) ?? false,
      appearance: BoxHomeAppearance.fromName(json['appearance'] as String?),
      onboardingSeen: (json['onboardingSeen'] as bool?) ?? false,
      checkForUpdates: (json['checkForUpdates'] as bool?) ?? true,
      dismissedUpdateVersion: json['dismissedUpdateVersion'] as String?,
    );
  }
}

/// Almacén cifrado de credenciales OAuth y metadatos de vinculación Drive
/// cumpliendo la Regla 4 de `agents.md` (cero tokens en `.db` o texto plano).
class DriveCredentialsStore {
  DriveCredentialsStore([SecureKeyValueStore? backend])
    : _backend = backend ?? FlutterSecureKeyValueStore();

  final SecureKeyValueStore _backend;

  bool get isUsingEphemeralFallback {
    final backend = _backend;
    return backend is FlutterSecureKeyValueStore &&
        backend.isUsingEphemeralFallback;
  }

  bool get isUsingEncryptedVaultFallback {
    final backend = _backend;
    return backend is FlutterSecureKeyValueStore &&
        backend.isUsingEncryptedVaultFallback;
  }

  static const _kDeviceIdKey = 'boxhome.device_id.v1';
  static const _kOAuthConfigKey = 'boxhome.oauth_client_config.v1';
  static const _kOAuthTokensKey = 'boxhome.oauth_tokens.v1';
  static const _kDriveBindingKey = 'boxhome.drive_binding.v1';
  static const _kBrowserUxPrefsKey = 'boxhome.browser_ux_prefs.v1';

  Future<String> getOrCreateDeviceId() async {
    final existing = await _backend.read(_kDeviceIdKey);
    if (existing != null && existing.trim().isNotEmpty) {
      return existing.trim();
    }
    final created = const Uuid().v4();
    await _backend.write(_kDeviceIdKey, created);
    return created;
  }

  Future<OAuthClientConfig> readOAuthClientConfig() async {
    final raw = await _backend.read(_kOAuthConfigKey);
    if (raw == null || raw.trim().isEmpty) {
      return const OAuthClientConfig();
    }
    try {
      return OAuthClientConfig.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return const OAuthClientConfig();
    }
  }

  Future<void> saveOAuthClientConfig(OAuthClientConfig config) async {
    await _backend.write(_kOAuthConfigKey, jsonEncode(config.toJson()));
  }

  Future<OAuthSessionTokens?> readSessionTokens() async {
    final raw = await _backend.read(_kOAuthTokensKey);
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      return OAuthSessionTokens.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSessionTokens(OAuthSessionTokens tokens) async {
    await _backend.write(_kOAuthTokensKey, jsonEncode(tokens.toJson()));
  }

  Future<DriveInventoryBinding?> readDriveBinding() async {
    final raw = await _backend.read(_kDriveBindingKey);
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      return DriveInventoryBinding.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveDriveBinding(DriveInventoryBinding binding) async {
    await _backend.write(_kDriveBindingKey, jsonEncode(binding.toJson()));
  }

  Future<void> clearDriveBinding() => _backend.delete(_kDriveBindingKey);

  Future<void> clearSession() async {
    await _backend.delete(_kOAuthTokensKey);
    await _backend.delete(_kDriveBindingKey);
  }

  Future<BrowserUxPreferences> readBrowserUxPreferences() async {
    final raw = await _backend.read(_kBrowserUxPrefsKey);
    if (raw == null || raw.trim().isEmpty) {
      return const BrowserUxPreferences();
    }
    try {
      return BrowserUxPreferences.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return const BrowserUxPreferences();
    }
  }

  Future<void> saveBrowserUxPreferences(BrowserUxPreferences prefs) async {
    await _backend.write(_kBrowserUxPrefsKey, jsonEncode(prefs.toJson()));
  }
}
