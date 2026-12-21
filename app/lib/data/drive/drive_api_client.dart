import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Excepción HTTP `412 Precondition Failed` ante colisión de `If-Match: <etag>`.
class DrivePreconditionFailedException implements Exception {
  const DrivePreconditionFailedException({
    required this.fileId,
    required this.attemptedEtag,
  });

  final String fileId;
  final String? attemptedEtag;

  @override
  String toString() =>
      'Conflicto concurrente (412 Precondition Failed) en archivo Drive '
      '$fileId con If-Match=$attemptedEtag.';
}

class DriveResourceNotAccessibleException implements Exception {
  const DriveResourceNotAccessibleException({
    required this.resourceId,
    required this.statusCode,
    this.details,
  });

  final String resourceId;
  final int statusCode;
  final String? details;

  @override
  String toString() =>
      'Recurso Drive no accesible bajo drive.file ($statusCode) para '
      '$resourceId. Autorizá la carpeta compartida mediante Google Picker.';
}

/// Google rechazó una escritura (`403`) porque la cuenta puede ver la
/// carpeta pero no es editora: el dueño no la agregó con *Agregar persona*.
class DriveWritePermissionDeniedException implements Exception {
  const DriveWritePermissionDeniedException({
    required this.resourceId,
    this.details,
  });

  final String resourceId;
  final String? details;

  @override
  String toString() =>
      'El dueño del inventario todavía no te dio permiso para editar. '
      'Pedile que te agregue como editor en Compartir y Ajustes → Agregar '
      'persona. Mientras tanto podés ver el inventario.';
}

/// Google rechazó quitar un permiso de la carpeta porque adentro hay un
/// archivo (p. ej. un `.bak` o una foto que subió un invitado) al que BoxHome
/// no tiene acceso bajo `drive.file`. Se destraba eligiéndolo en Google Picker.
class DriveChildFileNotAuthorizedException implements Exception {
  const DriveChildFileNotAuthorizedException({
    required this.childFileId,
    this.details,
  });

  final String childFileId;
  final String? details;

  /// Extrae el `fileId` del hijo del mensaje de Drive: "...access to the
  /// child file `<id>`, which would be affected by the operation on the parent."
  static String? tryParseChildFileId(String? message) {
    if (message == null) return null;
    final match = RegExp(r'''child (?:file|item)\W*([A-Za-z0-9_-]{10,})''').firstMatch(message);
    return match?.group(1);
  }

  @override
  String toString() =>
      'Google no deja quitar el acceso porque en la carpeta hay un archivo '
      '($childFileId) que BoxHome todavía no puede modificar. Elegilo en '
      'Google Picker para autorizarlo.';
}

class DriveApiException implements Exception {
  const DriveApiException({
    required this.statusCode,
    required this.message,
    this.activationUrl,
    this.rawBody,
  });

  final int statusCode;
  final String message;
  final String? activationUrl;
  final String? rawBody;

  @override
  String toString() => 'DriveApiException($statusCode): $message';
}

class DriveFileMetadata {
  const DriveFileMetadata({
    required this.id,
    required this.name,
    required this.mimeType,
    this.etag,
    this.headRevisionId,
    this.md5Checksum,
    this.modifiedTimeIso,
    this.trashed = false,
    this.ownedByMe,
  });

  final String id;
  final String name;
  final String mimeType;
  final String? etag;
  final String? headRevisionId;
  final String? md5Checksum;
  final String? modifiedTimeIso;
  final bool trashed;

  /// `ownedByMe` de Drive: `false` si el archivo es de otra cuenta (carpeta
  /// compartida por el dueño del inventario). `null` si Drive no lo informó.
  final bool? ownedByMe;

  /// Token de versión prioritario para `If-Match` en Drive API v3 (`ETag` HTTP).
  String? get versionTag => etag ?? headRevisionId;

  /// `modifiedTime` parseado a UTC, o `null` si Drive no lo informó.
  DateTime? get modifiedTimeUtc {
    final raw = modifiedTimeIso?.trim() ?? '';
    if (raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toUtc();
  }

  factory DriveFileMetadata.fromJson(
    Map<String, dynamic> json, {
    String? httpHeaderEtag,
  }) {
    final headerTag = httpHeaderEtag?.trim();
    final bodyTag = (json['etag'] as String?)?.trim();
    return DriveFileMetadata(
      id: json['id']! as String,
      name: (json['name'] as String?) ?? '',
      mimeType: (json['mimeType'] as String?) ?? 'application/octet-stream',
      etag: (headerTag != null && headerTag.isNotEmpty) ? headerTag : bodyTag,
      headRevisionId: json['headRevisionId'] as String?,
      md5Checksum: json['md5Checksum'] as String?,
      modifiedTimeIso: json['modifiedTime'] as String?,
      trashed: (json['trashed'] as bool?) ?? false,
      ownedByMe: json['ownedByMe'] as bool?,
    );
  }
}

class DriveDownloadedFile {
  const DriveDownloadedFile({
    required this.metadata,
    required this.bytes,
  });

  final DriveFileMetadata metadata;
  final Uint8List bytes;
}

class DrivePermissionRecord {
  const DrivePermissionRecord({
    required this.id,
    required this.type,
    required this.role,
    this.emailAddress,
    this.displayName,
  });

  final String id;
  final String type;
  final String role;
  final String? emailAddress;
  final String? displayName;

  bool get isOwner => role == 'owner';

  String get displayLabel {
    final name = displayName?.trim() ?? '';
    final email = emailAddress?.trim() ?? '';
    if (name.isNotEmpty && email.isNotEmpty && name.toLowerCase() != email.toLowerCase()) {
      return '$name ($email)';
    }
    if (email.isNotEmpty) return email;
    if (name.isNotEmpty) return name;
    return type == 'anyone' ? 'Cualquier persona con el enlace' : 'Usuario ($id)';
  }

  factory DrivePermissionRecord.fromJson(Map<String, dynamic> json) {
    return DrivePermissionRecord(
      id: (json['id'] as String?) ?? '',
      type: (json['type'] as String?) ?? 'user',
      role: (json['role'] as String?) ?? 'reader',
      emailAddress: (json['emailAddress'] as String?)?.trim(),
      displayName: (json['displayName'] as String?)?.trim(),
    );
  }
}

/// Contrato de transporte contra Google Drive REST API v3.
abstract interface class DriveRemoteDataSource {
  Future<DriveFileMetadata> createFolder({
    required String name,
    String? parentId,
  });

  Future<DriveFileMetadata> getMetadata(String fileId);

  Future<List<DriveFileMetadata>> listChildrenInFolder(String folderId);

  /// Descubre carpetas de inventario BoxHome accesibles bajo `drive.file`
  /// (aquellas que contienen un `inventario.db` activo creado o autorizado).
  Future<List<DriveFileMetadata>> findInventoryFolders();

  /// Descarga metadatos + contenido. Si el llamador ya tiene los metadatos
  /// recién leídos (`knownMetadata`), se omite la petición de metadatos.
  Future<DriveDownloadedFile> downloadFile(
    String fileId, {
    DriveFileMetadata? knownMetadata,
  });

  /// Descarga únicamente el contenido (`alt=media`), en una sola petición.
  /// Para archivos inmutables como las fotos, donde no hace falta `ETag`.
  Future<Uint8List> downloadFileContent(String fileId);

  /// Descarga un archivo compartido con `anyone: reader` sin sesión ni Clave
  /// de API, por la URL pública de descarga de Drive. Sirve para la lectura
  /// sin cuenta: el `fileId` llega en el QR de invitación.
  Future<Uint8List> downloadPublicFileContent(String fileId);

  Future<DriveFileMetadata> createFileOnce({
    required String name,
    required String parentId,
    required String mimeType,
    required List<int> bytes,
    bool keepRevisionForever = false,
  });

  Future<DriveFileMetadata> updateFileConditional({
    required String fileId,
    required List<int> bytes,
    required String mimeType,
    String? ifMatchEtag,
    bool keepRevisionForever = false,
  });

  Future<void> deleteFile(String fileId);

  Future<List<DrivePermissionRecord>> listPermissions(String fileId);

  Future<DrivePermissionRecord> shareWithEmail({
    required String fileId,
    required String emailAddress,
    String role = 'writer',
    bool sendNotificationEmail = true,
    String? emailMessage,
  });

  Future<DrivePermissionRecord> shareWithAnyoneReadOnly(String fileId);

  Future<void> revokePermission({
    required String fileId,
    required String permissionId,
  });
}

/// Implementación HTTP directa sobre Google Drive REST API v3 (`drive.file`),
/// preservando cabeceras `ETag` e `If-Match` para bloqueo atómico y lectura
/// anónima mediante API Key cuando una carpeta está compartida como pública lector.
/// Si Google responde 401 a un pedido con token OAuth, renueva el token una
/// vez y reenvía el pedido. El token guardado puede estar invalidado antes de
/// su vencimiento local (revocación, apps en modo "Testing", reloj corrido).
class _RetryOnUnauthorizedClient extends http.BaseClient {
  _RetryOnUnauthorizedClient(this._inner, this._forceRefresh);

  final http.Client _inner;
  final Future<String> Function()? _forceRefresh;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final forceRefresh = _forceRefresh;
    final hasBearer =
        request.headers['Authorization']?.startsWith('Bearer ') ?? false;
    if (forceRefresh == null || !hasBearer || request is! http.Request) {
      return _inner.send(request);
    }
    final retryCopy = http.Request(request.method, request.url)
      ..headers.addAll(request.headers)
      ..followRedirects = request.followRedirects
      ..maxRedirects = request.maxRedirects
      ..persistentConnection = request.persistentConnection
      ..bodyBytes = request.bodyBytes;
    final res = await _inner.send(request);
    if (res.statusCode != 401) return res;
    final String token;
    try {
      token = await forceRefresh();
    } catch (_) {
      return _withRequest(res, request);
    }
    await res.stream.drain<void>();
    retryCopy.headers['Authorization'] = 'Bearer $token';
    final retried = await _inner.send(retryCopy);
    return retried.statusCode == 401 ? _withRequest(retried, retryCopy) : retried;
  }

  /// Asegura que la respuesta lleve su pedido: `_throwHttpError` lo usa para
  /// saber que el 401 fue con sesión OAuth (no lectura con Clave de API).
  static http.StreamedResponse _withRequest(
    http.StreamedResponse res,
    http.BaseRequest request,
  ) {
    if (res.request != null) return res;
    return http.StreamedResponse(
      res.stream,
      res.statusCode,
      contentLength: res.contentLength,
      request: request,
      headers: res.headers,
      isRedirect: res.isRedirect,
      persistentConnection: res.persistentConnection,
      reasonPhrase: res.reasonPhrase,
    );
  }

  @override
  void close() => _inner.close();
}

class GoogleDriveRestApiClient implements DriveRemoteDataSource {
  GoogleDriveRestApiClient({
    required this.accessTokenProvider,
    this.hasUserSessionProvider,
    this.readOnlyApiKeyProvider,
    Future<String> Function()? forceRefreshAccessToken,
    http.Client? httpClient,
  }) : _http = _RetryOnUnauthorizedClient(
         httpClient ?? http.Client(),
         forceRefreshAccessToken,
       );

  final Future<String> Function() accessTokenProvider;
  final Future<bool> Function()? hasUserSessionProvider;
  final Future<String?> Function()? readOnlyApiKeyProvider;
  final http.Client _http;

  static const _kFolderMime = 'application/vnd.google-apps.folder';

  /// Motivos con los que Google rechaza una Clave de API por su restricción
  /// de aplicación (sitio web, Android, iOS o IP). No son falta de permiso
  /// sobre la carpeta, así que no deben confundirse con ella.
  static const _kApiKeyRestrictionReasons = {
    'API_KEY_HTTP_REFERRER_BLOCKED',
    'API_KEY_ANDROID_APP_BLOCKED',
    'API_KEY_IOS_APP_BLOCKED',
    'API_KEY_IP_ADDRESS_BLOCKED',
  };
  /// Motivos de `403` que no son falta de permiso de edición (cuotas,
  /// límites de uso o API deshabilitada).
  static const _kNotPermissionReasons = {
    'SERVICE_DISABLED',
    'API_KEY_SERVICE_BLOCKED',
    'accessNotConfigured',
    'rateLimitExceeded',
    'userRateLimitExceeded',
    'dailyLimitExceeded',
    'sharingRateLimitExceeded',
    'storageQuotaExceeded',
    'quotaExceeded',
  };
  // Google Drive REST API v3 no expone `etag` como campo JSON en `fields`
  // (se recibe únicamente en la cabecera HTTP `ETag`).
  static const _kMetaFields =
      'id,name,mimeType,version,headRevisionId,md5Checksum,modifiedTime,trashed,ownedByMe';

  static bool isValidHttpEtag(String? value) {
    if (value == null) return false;
    final trimmed = value.trim();
    if (trimmed.length < 2) return false;
    return (trimmed.startsWith('"') && trimmed.endsWith('"')) ||
        (trimmed.startsWith('W/"') && trimmed.endsWith('"'));
  }

  Future<Map<String, String>> _authHeaders([Map<String, String>? extra]) async {
    final token = await accessTokenProvider();
    return {
      'Authorization': 'Bearer $token',
      ...?extra,
    };
  }

  /// Para operaciones de lectura (`GET`), usa Bearer OAuth si el usuario inició
  /// sesión; si está en modo invitado anónimo, usa `?key=<API_KEY>`.
  Future<({Map<String, String> headers, Map<String, String> query})>
  _prepareReadRequest(Map<String, String> baseQuery) async {
    final hasSession = hasUserSessionProvider == null
        ? true
        : await hasUserSessionProvider!();
    if (hasSession) {
      return (headers: await _authHeaders(), query: baseQuery);
    }
    final apiKey = (await readOnlyApiKeyProvider?.call())?.trim() ?? '';
    if (apiKey.isEmpty) {
      throw const DriveApiException(
        statusCode: 401,
        message:
            'Falta la Clave de API de Google para lectura sin cuenta. Iniciá sesión con Google.',
      );
    }
    // La guía de OAuth permite restringir la clave a `http://127.0.0.1/*`
    // (donde se sirve el puente de Picker): se envía ese Referer para que la
    // lectura sin cuenta funcione también con esa restricción.
    return (
      headers: const <String, String>{'Referer': 'http://127.0.0.1/'},
      query: {...baseQuery, 'key': apiKey},
    );
  }

  static String? _extractEtag(Map<String, String> headers) {
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == 'etag' && entry.value.trim().isNotEmpty) {
        return entry.value.trim();
      }
    }
    return null;
  }

  static ({String message, String? reason, String? activationUrl})
  _parseGoogleErrorBody(int statusCode, String body) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) {
      return (
        message: 'Error HTTP $statusCode al comunicar con Google Drive.',
        reason: null,
        activationUrl: null,
      );
    }
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map<String, dynamic>) {
        final err = decoded['error'];
        if (err is Map<String, dynamic>) {
          final rawMsg = (err['message'] as String?)?.trim();
          String? reason;
          final errors = err['errors'];
          if (errors is List && errors.isNotEmpty && errors.first is Map) {
            reason = ((errors.first as Map)['reason'] as String?)?.trim();
          }
          String? activationUrl;
          final details = err['details'];
          if (details is List) {
            for (final d in details) {
              if (d is Map) {
                final dReason = (d['reason'] as String?)?.trim();
                if (dReason == 'SERVICE_DISABLED' ||
                    dReason == 'API_KEY_SERVICE_BLOCKED' ||
                    (dReason != null &&
                        _kApiKeyRestrictionReasons.contains(dReason))) {
                  reason = dReason;
                }
                final meta = d['metadata'];
                if (meta is Map && meta['activationUrl'] is String) {
                  activationUrl = (meta['activationUrl'] as String).trim();
                }
              }
            }
          }
          if (reason == 'API_KEY_SERVICE_BLOCKED') {
            return (
              message:
                  'La Clave de API no tiene habilitada "Google Drive API" en Google Cloud Console. Marcala junto a Google Picker API para habilitar lectura sin cuenta.',
              reason: reason,
              activationUrl: activationUrl,
            );
          }
          if (reason != null && _kApiKeyRestrictionReasons.contains(reason)) {
            return (
              message:
                  'La Clave de API de Google tiene una restricción de aplicación que bloquea la lectura sin cuenta ($reason). En Google Cloud Console → Credenciales, poné "Restricciones de aplicación: Ninguna" (dejá las restricciones de API en Drive + Picker).',
              reason: reason,
              activationUrl: activationUrl,
            );
          }
          if (reason == 'SERVICE_DISABLED' || reason == 'accessNotConfigured') {
            return (
              message:
                  'La API de Google Drive no está habilitada en tu proyecto de Google Cloud. Habilitala y volvé a intentar.',
              reason: reason,
              activationUrl: activationUrl,
            );
          }
          if (rawMsg != null && rawMsg.isNotEmpty) {
            return (
              message: rawMsg,
              reason: reason,
              activationUrl: activationUrl,
            );
          }
        }
      }
    } catch (_) {
      // Cuerpo no JSON: devolvemos un resumen acotado
    }
    final compact = trimmed.length > 180
        ? '${trimmed.substring(0, 180)}…'
        : trimmed;
    return (message: compact, reason: null, activationUrl: null);
  }

  Never _throwHttpError(
    http.Response res, {
    String? resourceId,
    String? attemptedEtag,
    bool write = false,
  }) {
    if (res.statusCode == 412 && resourceId != null) {
      throw DrivePreconditionFailedException(
        fileId: resourceId,
        attemptedEtag: attemptedEtag,
      );
    }
    final usedOAuth =
        res.request?.headers['Authorization']?.startsWith('Bearer ') ?? false;
    if (res.statusCode == 401 && usedOAuth) {
      throw DriveApiException(
        statusCode: 401,
        message:
            'Google rechazó la sesión de Drive (venció o se cerró en otro dispositivo). Volvé a iniciar sesión: tus datos siguen en Drive.',
        rawBody: res.body,
      );
    }
    final parsed = _parseGoogleErrorBody(res.statusCode, res.body);
    // Una escritura rechazada con 403 (no 404) indica que la cuenta ve el
    // archivo pero no es editora.
    if (write &&
        res.statusCode == 403 &&
        !_kNotPermissionReasons.contains(parsed.reason) &&
        !_kApiKeyRestrictionReasons.contains(parsed.reason)) {
      throw DriveWritePermissionDeniedException(
        resourceId: resourceId ?? '',
        details: parsed.message,
      );
    }
    if ((res.statusCode == 403 || res.statusCode == 404) &&
        resourceId != null &&
        parsed.reason != 'SERVICE_DISABLED' &&
        parsed.reason != 'API_KEY_SERVICE_BLOCKED' &&
        parsed.reason != 'accessNotConfigured' &&
        !_kApiKeyRestrictionReasons.contains(parsed.reason)) {
      throw DriveResourceNotAccessibleException(
        resourceId: resourceId,
        statusCode: res.statusCode,
        details: parsed.message,
      );
    }
    throw DriveApiException(
      statusCode: res.statusCode,
      message: parsed.message,
      activationUrl: parsed.activationUrl,
      rawBody: res.body,
    );
  }

  @override
  Future<DriveFileMetadata> createFolder({
    required String name,
    String? parentId,
  }) async {
    final payload = <String, dynamic>{
      'name': name,
      'mimeType': _kFolderMime,
      if (parentId != null) 'parents': [parentId],
    };
    final res = await _http.post(
      Uri.https('www.googleapis.com', '/drive/v3/files', {
        'fields': _kMetaFields,
      }),
      headers: await _authHeaders({'Content-Type': 'application/json'}),
      body: jsonEncode(payload),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      _throwHttpError(res, write: true);
    }
    return DriveFileMetadata.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
      httpHeaderEtag: _extractEtag(res.headers),
    );
  }

  /// `GET` de lectura sobre un archivo. Con sesión, si Google lo niega
  /// (403/404) reintenta con la Clave de API: con `drive.file` el invitado no
  /// ve con su cuenta lo que subió el dueño (p. ej. sus fotos), pero la
  /// carpeta tiene lectura pública (`anyone: reader`).
  Future<http.Response> _getFileForRead(
    String fileId,
    Map<String, String> baseQuery,
  ) async {
    final req = await _prepareReadRequest(baseQuery);
    final uri = Uri.https(
      'www.googleapis.com',
      '/drive/v3/files/$fileId',
      req.query,
    );
    final res = await _http.get(uri, headers: req.headers);
    final usedOAuth = req.headers.containsKey('Authorization');
    if (!usedOAuth || (res.statusCode != 403 && res.statusCode != 404)) {
      return res;
    }
    final apiKey = (await readOnlyApiKeyProvider?.call())?.trim() ?? '';
    if (apiKey.isEmpty) return res;
    final publicRes = await _http.get(
      Uri.https('www.googleapis.com', '/drive/v3/files/$fileId', {
        ...baseQuery,
        'key': apiKey,
      }),
      headers: const {'Referer': 'http://127.0.0.1/'},
    );
    return publicRes.statusCode >= 200 && publicRes.statusCode < 300
        ? publicRes
        : res;
  }

  @override
  Future<DriveFileMetadata> getMetadata(String fileId) async {
    final res = await _getFileForRead(fileId, {'fields': _kMetaFields});
    if (res.statusCode < 200 || res.statusCode >= 300) {
      _throwHttpError(res, resourceId: fileId);
    }
    return DriveFileMetadata.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
      httpHeaderEtag: _extractEtag(res.headers),
    );
  }

  @override
  Future<List<DriveFileMetadata>> listChildrenInFolder(String folderId) async {
    // Primero verificamos acceso directo a la carpeta
    await getMetadata(folderId);

    final escapedId = folderId.replaceAll("'", r"\'");
    final out = <DriveFileMetadata>[];
    String? pageToken;
    do {
      final req = await _prepareReadRequest({
        'q': "'$escapedId' in parents and trashed = false",
        'pageSize': '1000',
        'orderBy': 'createdTime asc',
        'fields': 'nextPageToken,files($_kMetaFields)',
        'pageToken': ?pageToken,
      });
      final res = await _http.get(
        Uri.https('www.googleapis.com', '/drive/v3/files', req.query),
        headers: req.headers,
      );
      if (res.statusCode < 200 || res.statusCode >= 300) {
        _throwHttpError(res, resourceId: folderId);
      }
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final list = (data['files'] as List?) ?? const [];
      out.addAll(
        list.map((e) => DriveFileMetadata.fromJson(e as Map<String, dynamic>)),
      );
      final next = (data['nextPageToken'] as String?)?.trim() ?? '';
      pageToken = next.isEmpty ? null : next;
    } while (pageToken != null);
    return List.unmodifiable(out);
  }

  @override
  Future<List<DriveFileMetadata>> findInventoryFolders() async {
    final res = await _http.get(
      Uri.https('www.googleapis.com', '/drive/v3/files', {
        'q': "name = 'inventario.db' and trashed = false",
        'pageSize': '30',
        'orderBy': 'modifiedTime desc',
        'fields': 'files(id,name,parents,modifiedTime)',
      }),
      headers: await _authHeaders(),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      _throwHttpError(res);
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final list = (data['files'] as List?) ?? const [];
    final seenFolderIds = <String>{};
    final folders = <DriveFileMetadata>[];

    for (final raw in list) {
      if (raw is! Map<String, dynamic>) continue;
      final parents = raw['parents'];
      if (parents is! List || parents.isEmpty) continue;
      final parentId = (parents.first as String?)?.trim() ?? '';
      if (parentId.isEmpty || !seenFolderIds.add(parentId)) continue;
      try {
        final meta = await getMetadata(parentId);
        if (!meta.trashed) {
          folders.add(meta);
        }
      } catch (_) {
        // Si un padre ya no es accesible, seguimos con el resto.
      }
    }
    return folders;
  }

  Future<http.Response> _getMedia(String fileId) async {
    final mediaRes = await _getFileForRead(fileId, {'alt': 'media'});
    if (mediaRes.statusCode < 200 || mediaRes.statusCode >= 300) {
      _throwHttpError(mediaRes, resourceId: fileId);
    }
    return mediaRes;
  }

  @override
  Future<Uint8List> downloadFileContent(String fileId) async {
    final hasSession = hasUserSessionProvider == null
        ? true
        : await hasUserSessionProvider!();
    if (!hasSession) return downloadPublicFileContent(fileId);
    try {
      final mediaRes = await _getMedia(fileId);
      return mediaRes.bodyBytes;
    } on DriveResourceNotAccessibleException {
      // Con `drive.file` un editor invitado no ve con su cuenta lo que subió
      // el dueño (p. ej. sus fotos), pero la carpeta es de lectura pública.
      return downloadPublicFileContent(fileId);
    }
  }

  @override
  Future<Uint8List> downloadPublicFileContent(String fileId) async {
    // La URL pública puede servir una copia cacheada por Google (p. ej. un
    // inventario sin las cajas recién creadas). Con Clave de API, la Drive
    // API devuelve siempre la última versión; si falla, se usa la URL pública.
    final apiKey = (await readOnlyApiKeyProvider?.call())?.trim() ?? '';
    if (apiKey.isNotEmpty) {
      try {
        final apiRes = await _http.get(
          Uri.https('www.googleapis.com', '/drive/v3/files/$fileId', {
            'alt': 'media',
            'key': apiKey,
          }),
          headers: const {
            'Referer': 'http://127.0.0.1/',
            'Cache-Control': 'no-cache',
          },
        );
        if (apiRes.statusCode >= 200 && apiRes.statusCode < 300) {
          return apiRes.bodyBytes;
        }
      } catch (_) {
        // Se sigue con la URL pública.
      }
    }
    final res = await _http.get(
      Uri.https('drive.usercontent.google.com', '/download', {
        'id': fileId,
        'export': 'download',
        'confirm': 't',
        // Evita que un caché intermedio devuelva una versión vieja.
        'nocache': DateTime.now().millisecondsSinceEpoch.toString(),
      }),
      headers: const {'Cache-Control': 'no-cache'},
    );
    final contentType = res.headers['content-type']?.toLowerCase() ?? '';
    // Si el archivo no es público, Google responde con una página HTML (de
    // inicio de sesión o de error) en lugar del contenido.
    if (res.statusCode < 200 ||
        res.statusCode >= 300 ||
        contentType.startsWith('text/html')) {
      throw DriveResourceNotAccessibleException(
        resourceId: fileId,
        statusCode: res.statusCode,
        details: contentType.startsWith('text/html')
            ? 'el archivo no es de lectura pública'
            : 'descarga pública rechazada',
      );
    }
    return res.bodyBytes;
  }

  @override
  Future<DriveDownloadedFile> downloadFile(
    String fileId, {
    DriveFileMetadata? knownMetadata,
  }) async {
    final meta = knownMetadata ?? await getMetadata(fileId);
    final mediaRes = await _getMedia(fileId);
    final mediaEtag = _extractEtag(mediaRes.headers);
    final mergedMeta = mediaEtag != null && mediaEtag != meta.etag
        ? DriveFileMetadata(
            id: meta.id,
            name: meta.name,
            mimeType: meta.mimeType,
            etag: mediaEtag,
            headRevisionId: meta.headRevisionId,
            md5Checksum: meta.md5Checksum,
            modifiedTimeIso: meta.modifiedTimeIso,
            trashed: meta.trashed,
          )
        : meta;

    return DriveDownloadedFile(
      metadata: mergedMeta,
      bytes: mediaRes.bodyBytes,
    );
  }

  @override
  Future<DriveFileMetadata> createFileOnce({
    required String name,
    required String parentId,
    required String mimeType,
    required List<int> bytes,
    bool keepRevisionForever = false,
  }) async {
    const boundary = 'boxhome_multipart_boundary_v3';
    final metaJson = jsonEncode({
      'name': name,
      'parents': [parentId],
      'mimeType': mimeType,
    });

    final body = BytesBuilder(copy: false)
      ..add(utf8.encode('--$boundary\r\n'))
      ..add(utf8.encode('Content-Type: application/json; charset=UTF-8\r\n\r\n'))
      ..add(utf8.encode('$metaJson\r\n'))
      ..add(utf8.encode('--$boundary\r\n'))
      ..add(utf8.encode('Content-Type: $mimeType\r\n\r\n'))
      ..add(bytes)
      ..add(utf8.encode('\r\n--$boundary--\r\n'));

    final res = await _http.post(
      Uri.https('www.googleapis.com', '/upload/drive/v3/files', {
        'uploadType': 'multipart',
        'fields': _kMetaFields,
        if (keepRevisionForever) 'keepRevisionForever': 'true',
      }),
      headers: await _authHeaders({
        'Content-Type': 'multipart/related; boundary=$boundary',
      }),
      body: body.takeBytes(),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      _throwHttpError(res, write: true);
    }
    return DriveFileMetadata.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
      httpHeaderEtag: _extractEtag(res.headers),
    );
  }

  @override
  Future<DriveFileMetadata> updateFileConditional({
    required String fileId,
    required List<int> bytes,
    required String mimeType,
    String? ifMatchEtag,
    bool keepRevisionForever = false,
  }) async {
    final extraHeaders = <String, String>{
      'Content-Type': mimeType,
      if (isValidHttpEtag(ifMatchEtag)) 'If-Match': ifMatchEtag!.trim(),
    };
    final res = await _http.patch(
      Uri.https('www.googleapis.com', '/upload/drive/v3/files/$fileId', {
        'uploadType': 'media',
        'fields': _kMetaFields,
        if (keepRevisionForever) 'keepRevisionForever': 'true',
      }),
      headers: await _authHeaders(extraHeaders),
      body: bytes,
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      _throwHttpError(
        res,
        resourceId: fileId,
        attemptedEtag: ifMatchEtag,
        write: true,
      );
    }
    return DriveFileMetadata.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
      httpHeaderEtag: _extractEtag(res.headers),
    );
  }

  @override
  Future<void> deleteFile(String fileId) async {
    final res = await _http.delete(
      Uri.https('www.googleapis.com', '/drive/v3/files/$fileId'),
      headers: await _authHeaders(),
    );
    if (res.statusCode == 404) return;
    if (res.statusCode < 200 || res.statusCode >= 300) {
      _throwHttpError(res, resourceId: fileId, write: true);
    }
  }

  static const _kPermissionFields = 'id,type,role,emailAddress,displayName';

  @override
  Future<List<DrivePermissionRecord>> listPermissions(String fileId) async {
    final res = await _http.get(
      Uri.https('www.googleapis.com', '/drive/v3/files/$fileId/permissions', {
        'fields': 'permissions($_kPermissionFields)',
        'pageSize': '100',
      }),
      headers: await _authHeaders(),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      _throwHttpError(res);
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final list = (data['permissions'] as List?) ?? const [];
    final records = list
        .whereType<Map<String, dynamic>>()
        .map(DrivePermissionRecord.fromJson)
        .toList();
    records.sort((a, b) {
      if (a.isOwner != b.isOwner) return a.isOwner ? -1 : 1;
      final aKey = (a.emailAddress ?? a.displayName ?? a.id).toLowerCase();
      final bKey = (b.emailAddress ?? b.displayName ?? b.id).toLowerCase();
      return aKey.compareTo(bKey);
    });
    return records;
  }

  @override
  Future<DrivePermissionRecord> shareWithEmail({
    required String fileId,
    required String emailAddress,
    String role = 'writer',
    bool sendNotificationEmail = true,
    String? emailMessage,
  }) async {
    final normalizedEmail = emailAddress.trim();
    final message = emailMessage?.trim() ?? '';
    final res = await _http.post(
      Uri.https('www.googleapis.com', '/drive/v3/files/$fileId/permissions', {
        'sendNotificationEmail': sendNotificationEmail ? 'true' : 'false',
        if (sendNotificationEmail && message.isNotEmpty) 'emailMessage': message,
        'fields': _kPermissionFields,
      }),
      headers: await _authHeaders({'Content-Type': 'application/json'}),
      body: jsonEncode({
        'type': 'user',
        'role': role,
        'emailAddress': normalizedEmail,
      }),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      _throwHttpError(res);
    }
    return DrivePermissionRecord.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  @override
  Future<DrivePermissionRecord> shareWithAnyoneReadOnly(String fileId) async {
    final res = await _http.post(
      Uri.https('www.googleapis.com', '/drive/v3/files/$fileId/permissions', {
        'fields': _kPermissionFields,
      }),
      headers: await _authHeaders({'Content-Type': 'application/json'}),
      body: jsonEncode({
        'type': 'anyone',
        'role': 'reader',
      }),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      _throwHttpError(res);
    }
    return DrivePermissionRecord.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  @override
  Future<void> revokePermission({
    required String fileId,
    required String permissionId,
  }) async {
    final res = await _http.delete(
      Uri.https(
        'www.googleapis.com',
        '/drive/v3/files/$fileId/permissions/$permissionId',
      ),
      headers: await _authHeaders(),
    );
    if (res.statusCode == 404) return;
    if (res.statusCode == 403) {
      final parsed = _parseGoogleErrorBody(res.statusCode, res.body);
      final childId =
          DriveChildFileNotAuthorizedException.tryParseChildFileId(
            parsed.message,
          );
      if (childId != null) {
        throw DriveChildFileNotAuthorizedException(
          childFileId: childId,
          details: parsed.message,
        );
      }
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      _throwHttpError(res);
    }
  }
}
