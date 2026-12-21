import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'drive_credentials_store.dart';

/// Alcance exclusivo no sensible exigido por la invariante de `docs/google_drive_oauth.md`.
const String kGoogleDriveFileScope = 'https://www.googleapis.com/auth/drive.file';
const List<String> kAllowedBoxHomeScopes = [
  kGoogleDriveFileScope,
  'openid',
  'email',
];

class OAuthFlowException implements Exception {
  const OAuthFlowException(this.message);

  final String message;

  @override
  String toString() => 'OAuthFlowException: $message';
}

/// Resultado devuelto por Google Picker tras autorizar una carpeta compartida
/// desde una segunda cuenta Google bajo el permiso no sensible `drive.file`.
class PickerAuthorizedSelection {
  const PickerAuthorizedSelection({
    required this.folderId,
    this.folderName,
    this.authorizedFileIds = const [],
  });

  final String folderId;
  final String? folderName;
  final List<String> authorizedFileIds;
}

/// Servicio OAuth 2.0 + PKCE (`S256`) y puente local de Google Picker
/// para escritorio (Windows/Linux) y Android.
class GoogleOAuthService {
  GoogleOAuthService({
    required this.credentialsStore,
    http.Client? httpClient,
    Future<bool> Function(Uri url)? externalUrlLauncher,
    this.waitForForeground,
    DateTime Function()? clock,
  }) : _http = httpClient ?? http.Client(),
       _launchUrl = externalUrlLauncher ?? _defaultLaunchUrl,
       _launchPickerUrl = externalUrlLauncher ?? _defaultLaunchPickerUrl,
       _clock = clock ?? DateTime.now;

  final DriveCredentialsStore credentialsStore;
  final http.Client _http;
  final Future<bool> Function(Uri url) _launchUrl;
  final Future<bool> Function(Uri url) _launchPickerUrl;
  final Future<void> Function()? waitForForeground;
  final DateTime Function() _clock;

  static Future<bool> _defaultLaunchUrl(Uri url) {
    return launchUrl(url, mode: LaunchMode.externalApplication);
  }

  static const _browserChannel = MethodChannel('boxhome/browser');

  /// En Android abre Google Picker en Chrome si está instalado: ahí suele
  /// estar la sesión de Google del teléfono y el selector no pide iniciar
  /// sesión. Si no hay Chrome, usa el navegador predeterminado.
  static Future<bool> _defaultLaunchPickerUrl(Uri url) async {
    if (Platform.isAndroid) {
      try {
        final opened = await _browserChannel.invokeMethod<bool>(
          'openInChrome',
          {'url': url.toString()},
        );
        if (opened == true) return true;
      } on PlatformException {
        // Sin Chrome o canal no disponible: se usa el navegador predeterminado.
      } on MissingPluginException {
        // Ídem.
      }
    }
    return _defaultLaunchUrl(url);
  }

  /// Verifica que jamás se solicite un alcance restringido como `.../auth/drive`.
  static void assertNonSensitiveScopes(Iterable<String> scopes) {
    for (final s in scopes) {
      final normalized = s.trim();
      if (normalized == 'https://www.googleapis.com/auth/drive' ||
          normalized.startsWith(
            'https://www.googleapis.com/auth/drive.metadata',
          ) ||
          normalized == 'https://www.googleapis.com/auth/docs') {
        throw ArgumentError.value(
          normalized,
          'scopes',
          'Alcance restringido prohibido en BoxHome; usar únicamente drive.file.',
        );
      }
    }
    if (!scopes.contains(kGoogleDriveFileScope)) {
      throw ArgumentError(
        'Los alcances OAuth deben incluir obligatoriamente $kGoogleDriveFileScope.',
      );
    }
  }

  static String generatePkceVerifier([Random? random]) {
    const alphabet =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final rng = random ?? Random.secure();
    final chars = List<String>.generate(
      64,
      (_) => alphabet[rng.nextInt(alphabet.length)],
    );
    return chars.join();
  }

  static String computePkceChallengeS256(String verifier) {
    final digest = sha256.convert(ascii.encode(verifier));
    return base64UrlEncode(digest.bytes).replaceAll('=', '');
  }

  ({String clientId, String? clientSecret}) _resolvePlatformClient(
    OAuthClientConfig cfg,
  ) {
    if (Platform.isAndroid && cfg.hasAndroidClient) {
      return (clientId: cfg.androidClientId.trim(), clientSecret: null);
    }
    if (cfg.hasDesktopClient) {
      final secret = cfg.desktopClientSecret.trim();
      return (
        clientId: cfg.desktopClientId.trim(),
        clientSecret: secret.isEmpty ? null : secret,
      );
    }
    if (cfg.hasAndroidClient) {
      return (clientId: cfg.androidClientId.trim(), clientSecret: null);
    }
    throw const OAuthFlowException(
      'Configurá primero tus credenciales OAuth en Compartir y Ajustes '
      '(podés importar el archivo .json de Google Cloud Console).',
    );
  }

  /// Ejecuta el flujo interactivo OAuth 2.0 + PKCE sobre loopback `127.0.0.1`.
  Future<OAuthSessionTokens> signInInteractive({
    List<String> scopes = kAllowedBoxHomeScopes,
    Duration timeout = const Duration(minutes: 3),
  }) async {
    assertNonSensitiveScopes(scopes);
    final cfg = await credentialsStore.readOAuthClientConfig();
    final resolvedClient = _resolvePlatformClient(cfg);
    final clientId = resolvedClient.clientId;
    final verifier = generatePkceVerifier();
    final challenge = computePkceChallengeS256(verifier);
    final csrfState = generatePkceVerifier().substring(0, 24);

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final redirectUri = 'http://127.0.0.1:${server.port}/oauth2callback';

    final authUri = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
      'client_id': clientId,
      'redirect_uri': redirectUri,
      'response_type': 'code',
      'scope': scopes.join(' '),
      'code_challenge': challenge,
      'code_challenge_method': 'S256',
      'access_type': 'offline',
      'prompt': 'consent',
      'state': csrfState,
    });

    final codeCompleter = Completer<String>();
    late final StreamSubscription<HttpRequest> sub;
    sub = server.listen((request) async {
      if (request.uri.path != '/oauth2callback') {
        request.response
          ..statusCode = HttpStatus.notFound
          ..write('Ruta no encontrada');
        await request.response.close();
        return;
      }

      final error = request.uri.queryParameters['error'];
      final returnedState = request.uri.queryParameters['state'];
      final code = request.uri.queryParameters['code'];

      request.response.headers.contentType = ContentType.html;
      if (error != null) {
        request.response.write(_buildCallbackHtml(
          ok: false,
          title: 'Autorización cancelada',
          detail: 'Google devolvió: $error. Podés cerrar esta pestaña.',
        ));
        await request.response.close();
        if (!codeCompleter.isCompleted) {
          codeCompleter.completeError(
            OAuthFlowException('Autorización OAuth cancelada ($error).'),
          );
        }
        return;
      }

      if (returnedState != csrfState || code == null || code.isEmpty) {
        request.response.write(_buildCallbackHtml(
          ok: false,
          title: 'Estado OAuth inválido',
          detail: 'No se pudo verificar el estado de seguridad de la sesión.',
        ));
        await request.response.close();
        if (!codeCompleter.isCompleted) {
          codeCompleter.completeError(
            const OAuthFlowException('Respuesta OAuth inválida o estado alterado.'),
          );
        }
        return;
      }

      request.response.write(_buildCallbackHtml(
        ok: true,
        title: 'Cuenta conectada con BoxHome',
        detail: 'Ya podés cerrar esta pestaña y volver a la aplicación.',
      ));
      await request.response.close();
      if (!codeCompleter.isCompleted) {
        codeCompleter.complete(code);
      }
    });

    try {
      final opened = await _launchUrl(authUri);
      if (!opened) {
        throw const OAuthFlowException(
          'No se pudo abrir el navegador del sistema para iniciar sesión.',
        );
      }
      final authCode = await codeCompleter.future.timeout(
        timeout,
        onTimeout: () => throw const OAuthFlowException(
          'Tiempo agotado esperando la autorización en el navegador.',
        ),
      );
      if (waitForForeground != null) {
        await waitForForeground!();
      }
      return await exchangeAuthorizationCode(
        code: authCode,
        codeVerifier: verifier,
        redirectUri: redirectUri,
        clientId: clientId,
        clientSecret: resolvedClient.clientSecret,
      );
    } finally {
      await sub.cancel();
      await server.close(force: true);
    }
  }

  Future<OAuthSessionTokens> exchangeAuthorizationCode({
    required String code,
    required String codeVerifier,
    required String redirectUri,
    required String clientId,
    String? clientSecret,
  }) async {
    final body = <String, String>{
      'code': code,
      'client_id': clientId,
      'redirect_uri': redirectUri,
      'grant_type': 'authorization_code',
      'code_verifier': codeVerifier,
    };
    if (clientSecret != null && clientSecret.trim().isNotEmpty) {
      body['client_secret'] = clientSecret.trim();
    }

    final res = await _postTokenWithNetworkRetry(body);

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw OAuthFlowException(
        'Error al canjear código OAuth (${res.statusCode}): ${res.body}',
      );
    }

    final json = jsonDecode(res.body) as Map<String, dynamic>;
    final accessToken = json['access_token'] as String?;
    final refreshToken = json['refresh_token'] as String?;
    final expiresIn = (json['expires_in'] as num?)?.toInt() ?? 3600;
    final scope = (json['scope'] as String?) ?? kGoogleDriveFileScope;

    if (accessToken == null || accessToken.isEmpty) {
      throw const OAuthFlowException('Google no devolvió access_token.');
    }
    if (!scope.split(' ').contains(kGoogleDriveFileScope)) {
      throw const OAuthFlowException(
        'No se otorgó el permiso requerido drive.file.',
      );
    }

    final email = await _fetchUserEmail(accessToken);
    final tokens = OAuthSessionTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAtUtc: _clock().toUtc().add(Duration(seconds: expiresIn)),
      accountEmail: email,
      scope: scope,
    );
    await credentialsStore.saveSessionTokens(tokens);
    return tokens;
  }

  Future<http.Response> _postTokenWithNetworkRetry(
    Map<String, String> body,
  ) async {
    final maxAttempts = waitForForeground != null ? 6 : 1;
    Object? lastError;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        return await _http.post(
          Uri.https('oauth2.googleapis.com', '/token'),
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          body: body,
        );
      } catch (e) {
        final isTransientNet = e is SocketException || e is http.ClientException;
        if (!isTransientNet || attempt == maxAttempts) {
          rethrow;
        }
        lastError = e;
        if (waitForForeground != null) {
          await waitForForeground!();
        }
        await Future<void>.delayed(Duration(milliseconds: 450 * attempt));
      }
    }
    throw lastError ?? const OAuthFlowException('Error de red al canjear OAuth.');
  }

  Future<String> ensureValidAccessToken() async {
    final stored = await credentialsStore.readSessionTokens();
    if (stored == null) {
      throw const OAuthFlowException(
        'No hay sesión activa de Google Drive. Iniciá sesión en Compartir y Ajustes.',
      );
    }
    if (!stored.isExpiredAt(_clock().toUtc())) {
      return stored.accessToken;
    }
    return _refreshAccessToken(stored);
  }

  /// Renueva el token aunque todavía no haya vencido según el reloj local.
  /// Se usa cuando Google rechaza el token guardado con 401 (revocado o
  /// invalidado antes de tiempo, p. ej. apps OAuth en modo "Testing").
  Future<String> forceRefreshAccessToken() async {
    final stored = await credentialsStore.readSessionTokens();
    if (stored == null) {
      throw const OAuthFlowException(
        'No hay sesión activa de Google Drive. Iniciá sesión en Compartir y Ajustes.',
      );
    }
    return _refreshAccessToken(stored);
  }

  Future<String> _refreshAccessToken(OAuthSessionTokens stored) async {
    final nowUtc = _clock().toUtc();
    final refresh = stored.refreshToken;
    if (refresh == null || refresh.trim().isEmpty) {
      throw const OAuthFlowException(
        'La sesión de Google Drive expiró. Volvé a iniciar sesión.',
      );
    }

    final cfg = await credentialsStore.readOAuthClientConfig();
    final resolvedClient = _resolvePlatformClient(cfg);
    final body = <String, String>{
      'client_id': resolvedClient.clientId,
      'refresh_token': refresh,
      'grant_type': 'refresh_token',
    };
    if (resolvedClient.clientSecret != null &&
        resolvedClient.clientSecret!.isNotEmpty) {
      body['client_secret'] = resolvedClient.clientSecret!;
    }

    final res = await _postTokenWithNetworkRetry(body);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw OAuthFlowException(
        'No se pudo renovar el token OAuth (${res.statusCode}). Iniciá sesión nuevamente.',
      );
    }

    final json = jsonDecode(res.body) as Map<String, dynamic>;
    final nextAccess = json['access_token'] as String?;
    final expiresIn = (json['expires_in'] as num?)?.toInt() ?? 3600;
    if (nextAccess == null || nextAccess.isEmpty) {
      throw const OAuthFlowException('Respuesta de renovación sin access_token.');
    }

    final refreshed = OAuthSessionTokens(
      accessToken: nextAccess,
      refreshToken: (json['refresh_token'] as String?) ?? refresh,
      expiresAtUtc: nowUtc.add(Duration(seconds: expiresIn)),
      accountEmail: stored.accountEmail,
      scope: (json['scope'] as String?) ?? stored.scope,
    );
    await credentialsStore.saveSessionTokens(refreshed);
    return refreshed.accessToken;
  }

  Future<String?> _fetchUserEmail(String accessToken) async {
    try {
      final res = await _http.get(
        Uri.https('openidconnect.googleapis.com', '/v1/userinfo'),
        headers: {'Authorization': 'Bearer $accessToken'},
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        return data['email'] as String?;
      }
    } catch (_) {
      // El correo es informativo para Ajustes; no bloquea el flujo principal.
    }
    return null;
  }

  /// Lanza el selector oficial **Google Picker** para autorizar el acceso bajo
  /// `drive.file` a una carpeta compartida creada por otra cuenta Google.
  Future<PickerAuthorizedSelection> authorizeFolderWithGooglePicker({
    String? initialFolderId,
    Duration timeout = const Duration(minutes: 3),
  }) async {
    final accessToken = await ensureValidAccessToken();
    final cfg = await _readPickerConfig();
    final data = await _runPickerBridge(
      html: _buildGooglePickerBridgeHtml(
        accessToken: accessToken,
        developerKey: cfg.pickerApiKey.trim(),
        appId: cfg.pickerAppId.trim(),
        initialFolderId: initialFolderId,
      ),
      timeout: timeout,
    );
    final folderId = (data['folderId'] as String?)?.trim() ?? '';
    if (folderId.isEmpty) {
      throw const OAuthFlowException(
        'No se seleccionó una carpeta válida en Google Picker.',
      );
    }
    return PickerAuthorizedSelection(
      folderId: folderId,
      folderName: data['folderName'] as String?,
      authorizedFileIds: _readFileIds(data),
    );
  }

  /// Abre Google Picker mostrando solo [fileIds] para que la cuenta los elija
  /// y BoxHome gane acceso `drive.file` a ellos (p. ej. un `.bak` o una foto
  /// que subió un invitado y que bloquea quitarle el acceso a la carpeta).
  /// Devuelve los `fileId` elegidos.
  Future<List<String>> authorizeFilesWithGooglePicker({
    required List<String> fileIds,
    Duration timeout = const Duration(minutes: 3),
  }) async {
    final accessToken = await ensureValidAccessToken();
    final cfg = await _readPickerConfig();
    final data = await _runPickerBridge(
      html: _buildAuthorizeFilesPickerHtml(
        accessToken: accessToken,
        developerKey: cfg.pickerApiKey.trim(),
        appId: cfg.pickerAppId.trim(),
        fileIds: fileIds,
      ),
      timeout: timeout,
    );
    return _readFileIds(data);
  }

  Future<OAuthClientConfig> _readPickerConfig() async {
    final cfg = await credentialsStore.readOAuthClientConfig();
    if (cfg.pickerApiKey.trim().isEmpty) {
      throw const OAuthFlowException(
        'Para autorizar carpetas compartidas entre distintas cuentas Google con '
        'Google Picker, configurá la Clave de API de Google Picker en Ajustes.',
      );
    }
    return cfg;
  }

  static List<String> _readFileIds(Map<String, dynamic> data) {
    return (data['fileIds'] as List?)
            ?.map((e) => e.toString())
            .toList(growable: false) ??
        const <String>[];
  }

  /// Sirve [html] en `127.0.0.1` y espera el `POST /picker-result` con la
  /// selección. Una cancelación se informa como [OAuthFlowException].
  Future<Map<String, dynamic>> _runPickerBridge({
    required String html,
    required Duration timeout,
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final completer = Completer<Map<String, dynamic>>();
    late final StreamSubscription<HttpRequest> sub;

    sub = server.listen((req) async {
      if (req.uri.path == '/picker') {
        req.response.headers.contentType = ContentType.html;
        req.response.write(html);
        await req.response.close();
        return;
      }

      if (req.uri.path == '/picker-result' && req.method == 'POST') {
        final payload = await utf8.decoder.bind(req).join();
        final data = jsonDecode(payload) as Map<String, dynamic>;
        req.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write('{"ok":true}');
        await req.response.close();

        if (completer.isCompleted) return;
        if (data['cancelled'] == true) {
          completer.completeError(
            const OAuthFlowException('Selección en Google Picker cancelada.'),
          );
        } else {
          completer.complete(data);
        }
        return;
      }

      req.response
        ..statusCode = HttpStatus.notFound
        ..write('Not found');
      await req.response.close();
    });

    try {
      final pickerUrl = Uri.parse('http://127.0.0.1:${server.port}/picker');
      final opened = await _launchPickerUrl(pickerUrl);
      if (!opened) {
        throw const OAuthFlowException(
          'No se pudo abrir el navegador para mostrar Google Picker.',
        );
      }
      final data = await completer.future.timeout(
        timeout,
        onTimeout: () => throw const OAuthFlowException(
          'Tiempo agotado esperando la selección en Google Picker.',
        ),
      );
      if (waitForForeground != null) {
        await waitForForeground!();
      }
      return data;
    } finally {
      await sub.cancel();
      await server.close(force: true);
    }
  }

  /// Cierra la sesión solo en este dispositivo: borra los tokens locales.
  ///
  /// No llama a `oauth2/revoke`: revocar el token anula el permiso de la
  /// cuenta para BoxHome en **todos** sus dispositivos, y las sesiones de los
  /// demás quedaban rechazadas sin aviso. Quitar el acceso por completo se
  /// hace desde la cuenta de Google (Seguridad → Apps de terceros).
  Future<void> signOut() async {
    await credentialsStore.clearSession();
  }

  static String _buildCallbackHtml({
    required bool ok,
    required String title,
    required String detail,
  }) {
    final badgeColor = ok ? '#059669' : '#DC2626';
    final badgeBg = ok ? '#ECFDF5' : '#FEF2F2';
    return '''
<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>BoxHome — Google Drive OAuth</title>
  <style>
    body { margin:0; padding:16px; font-family: system-ui, sans-serif; background:#F8FAFC; color:#0F172A; display:flex; align-items:center; justify-content:center; min-height:100vh; box-sizing:border-box; }
    .card { background:#FFF; border:1px solid #E2E8F0; border-radius:22px; padding:28px; max-width:420px; width:100%; text-align:center; box-shadow:0 12px 28px -6px rgba(15,23,42,0.14); }
    .pill { display:inline-block; padding:4px 12px; border-radius:999px; font-size:12px; font-weight:700; color:$badgeColor; background:$badgeBg; margin-bottom:12px; }
    h1 { font-size:20px; margin:0 0 8px; }
    p { font-size:14px; color:#475569; line-height:1.5; margin:0; }
    .btn { display:inline-block; margin-top:16px; background:#D97706; color:#FFF; text-decoration:none; font-weight:700; font-size:14px; padding:11px 18px; border-radius:11px; }
  </style>
</head>
<body>
  <div class="card">
    <span class="pill">BoxHome · drive.file</span>
    <h1>$title</h1>
    <p>$detail</p>
    <a class="btn" id="back-btn" href="boxhome://oauth-return" style="display:none">Volver a BoxHome</a>
  </div>
  <script>
    if (/Android|iPhone|iPad/i.test(navigator.userAgent || '')) {
      document.getElementById('back-btn').style.display = 'inline-block';
      setTimeout(() => { window.location.href = 'boxhome://oauth-return'; }, 250);
    }
  </script>
</body>
</html>
''';
  }

  /// Página del Picker que muestra solo [fileIds] (`DocsView.setFileIds`):
  /// la cuenta los elige y BoxHome gana acceso `drive.file` a esos archivos.
  static String _buildAuthorizeFilesPickerHtml({
    required String accessToken,
    required String developerKey,
    required String appId,
    required List<String> fileIds,
  }) {
    final escapedToken = jsonEncode(accessToken);
    final escapedKey = jsonEncode(developerKey);
    final escapedAppId = jsonEncode(appId);
    final escapedIds = jsonEncode(fileIds);
    return '''
<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>BoxHome — Autorizá un archivo de la carpeta</title>
  <style>
    :root { color-scheme: light dark; --bg:#F8FAFC; --card:#FFFFFF; --border:#E2E8F0; --ink:#0F172A; --muted:#475569; --note:#FEF3C7; --note-ink:#92400E; }
    @media (prefers-color-scheme: dark) { :root { --bg:#121212; --card:#1E1E1E; --border:#2E2E2E; --ink:#F1F5F9; --muted:#A3A3A3; --note:#3A2A0A; --note-ink:#FCD34D; } }
    body { margin:0; padding:20px; font-family: system-ui, sans-serif; background:var(--bg); color:var(--ink); display:flex; align-items:center; justify-content:center; min-height:100vh; box-sizing:border-box; }
    .card { background:var(--card); border:1px solid var(--border); border-radius:22px; padding:24px; max-width:460px; width:100%; box-shadow:0 12px 28px -6px rgba(15,23,42,0.14); }
    .pill { display:inline-block; padding:4px 12px; border-radius:999px; font-size:12px; font-weight:700; color:#B45309; background:#FEF3C7; margin-bottom:12px; }
    h2 { margin:0 0 8px; font-size:20px; }
    p { color:var(--muted); font-size:15px; line-height:1.5; margin:0 0 12px; }
    .note { background:var(--note); color:var(--note-ink); border-radius:12px; padding:10px 12px; font-size:14px; line-height:1.45; margin-bottom:16px; }
    button { width:100%; background:#D97706; color:#FFF; border:none; border-radius:12px; padding:14px 16px; font-size:16px; font-weight:700; cursor:pointer; }
    button:disabled { opacity:0.55; cursor:default; }
    button.secondary { background:transparent; color:var(--muted); border:1px solid var(--border); margin-top:10px; font-weight:600; }
    #status { margin:14px 0 0; text-align:center; font-weight:600; }
  </style>
  <script src="https://apis.google.com/js/api.js"></script>
</head>
<body>
  <div class="card">
    <span class="pill">BoxHome · Quitar acceso</span>
    <h2>Autorizá un archivo de la carpeta</h2>
    <p>En la carpeta del inventario hay un archivo que subió otra persona. Google no deja quitarle el acceso hasta que BoxHome pueda modificarlo con tu cuenta.</p>
    <div class="note">Tocá el archivo que aparece en el selector y después <b>Seleccionar</b>. Usá la misma cuenta con la que entraste a BoxHome.</div>
    <button id="open" type="button" disabled>Cargando…</button>
    <button id="cancel" type="button" class="secondary">Cancelar</button>
    <p id="status"></p>
  </div>
  <script>
    const TOKEN = $escapedToken;
    const DEV_KEY = $escapedKey;
    const APP_ID = $escapedAppId;
    const FILE_IDS = $escapedIds;
    let finished = false;
    const openBtn = document.getElementById('open');
    const cancelBtn = document.getElementById('cancel');
    const statusEl = document.getElementById('status');

    async function postResult(body) {
      await fetch('/picker-result', {
        method: 'POST',
        headers: {'Content-Type': 'application/json'},
        body: JSON.stringify(body)
      });
    }

    function done(text) {
      openBtn.style.display = 'none';
      cancelBtn.style.display = 'none';
      if (/Android|iPhone|iPad/i.test(navigator.userAgent || '')) {
        statusEl.textContent = text + ' Volviendo a BoxHome…';
        setTimeout(() => { window.location.href = 'boxhome://oauth-return'; }, 250);
      } else {
        statusEl.textContent = text + ' Ya podés cerrar esta pestaña y volver a BoxHome.';
      }
    }

    function launchPicker() {
      statusEl.textContent = '';
      const view = new google.picker.DocsView(google.picker.ViewId.DOCS)
        .setFileIds(FILE_IDS.join(','))
        .setIncludeFolders(true)
        .setSelectFolderEnabled(true)
        .setMode(google.picker.DocsViewMode.LIST)
        .setLabel('Archivo a autorizar');
      let builder = new google.picker.PickerBuilder()
        .setOAuthToken(TOKEN)
        .setDeveloperKey(DEV_KEY)
        .setLocale('es-419')
        .enableFeature(google.picker.Feature.MULTISELECT_ENABLED)
        .setTitle('Tocá el archivo y después Seleccionar')
        .addView(view)
        .setCallback(async (data) => {
          if (data.action === google.picker.Action.PICKED) {
            if (finished) return;
            finished = true;
            const ids = (data.docs || []).map(d => d.id);
            await postResult({ fileIds: ids });
            done('Listo: archivo autorizado.');
          } else if (data.action === google.picker.Action.CANCEL) {
            statusEl.textContent = 'Tocá el botón para elegir el archivo, o Cancelar.';
          }
        });
      if (APP_ID) builder = builder.setAppId(APP_ID);
      builder.build().setVisible(true);
    }

    openBtn.addEventListener('click', launchPicker);
    cancelBtn.addEventListener('click', async () => {
      if (finished) return;
      finished = true;
      await postResult({ cancelled: true });
      openBtn.style.display = 'none';
      cancelBtn.style.display = 'none';
      statusEl.textContent = 'Cancelado. Volvé a BoxHome.';
    });
    gapi.load('picker', { callback: () => {
      openBtn.disabled = false;
      openBtn.textContent = 'Elegir el archivo';
    }});
  </script>
</body>
</html>
''';
  }

  static String _buildGooglePickerBridgeHtml({
    required String accessToken,
    required String developerKey,
    required String appId,
    String? initialFolderId,
  }) {
    final escapedToken = jsonEncode(accessToken);
    final escapedKey = jsonEncode(developerKey);
    final escapedAppId = jsonEncode(appId);
    final escapedParent = jsonEncode(initialFolderId ?? '');
    return '''
<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>BoxHome — Confirmá el inventario compartido</title>
  <style>
    :root { color-scheme: light dark; --bg:#F8FAFC; --card:#FFFFFF; --border:#E2E8F0; --ink:#0F172A; --muted:#475569; --note:#FEF3C7; --note-ink:#92400E; }
    @media (prefers-color-scheme: dark) { :root { --bg:#121212; --card:#1E1E1E; --border:#2E2E2E; --ink:#F1F5F9; --muted:#A3A3A3; --note:#3A2A0A; --note-ink:#FCD34D; } }
    body { margin:0; padding:20px; font-family: system-ui, sans-serif; background:var(--bg); color:var(--ink); display:flex; align-items:center; justify-content:center; min-height:100vh; box-sizing:border-box; }
    .card { background:var(--card); border:1px solid var(--border); border-radius:22px; padding:24px; max-width:460px; width:100%; box-shadow:0 12px 28px -6px rgba(15,23,42,0.14); }
    .pill { display:inline-block; padding:4px 12px; border-radius:999px; font-size:12px; font-weight:700; color:#B45309; background:#FEF3C7; margin-bottom:12px; }
    h2 { margin:0 0 8px; font-size:20px; }
    p, li { color:var(--muted); font-size:15px; line-height:1.5; }
    p { margin:0 0 12px; }
    ol { margin:0 0 14px; padding-left:22px; }
    li { margin-bottom:6px; }
    b { color:var(--ink); }
    .note { background:var(--note); color:var(--note-ink); border-radius:12px; padding:10px 12px; font-size:14px; line-height:1.45; margin-bottom:16px; }
    button { width:100%; background:#D97706; color:#FFF; border:none; border-radius:12px; padding:14px 16px; font-size:16px; font-weight:700; cursor:pointer; }
    button:disabled { opacity:0.55; cursor:default; }
    #status { margin:14px 0 0; text-align:center; font-weight:600; }
    button.secondary { background:transparent; color:var(--muted); border:1px solid var(--border); margin-top:10px; font-weight:600; }
    .steps { list-style:none; margin:0 0 14px; padding:0; }
    .steps li { display:flex; align-items:center; gap:10px; padding:8px 10px; border-radius:10px; margin-bottom:4px; }
    .steps li.next { background:var(--note); }
    .steps li.done b { color:#16A34A; }
    .steps .mark { width:18px; text-align:center; font-weight:700; }
    .steps .opt { font-size:13px; }
  </style>
  <script src="https://apis.google.com/js/api.js"></script>
</head>
<body>
  <div class="card">
    <span class="pill">BoxHome · Paso único</span>
    <h2>Confirmá el inventario compartido</h2>
    <p>Google necesita que toques cada archivo del inventario una sola vez para que BoxHome pueda abrirlo con tu cuenta. El selector se abre una vez por archivo.</p>
    <ul id="steps" class="steps"></ul>
    <div class="note">En cada vuelta tocá el archivo que te pide el título y después <b>Seleccionar</b>. Si Google te pide iniciar sesión, usá la misma cuenta con la que entraste a BoxHome.</div>
    <button id="open" type="button" disabled>Cargando…</button>
    <button id="cancel" type="button" class="secondary">Cancelar</button>
    <p id="status"></p>
  </div>
  <script>
    const TOKEN = $escapedToken;
    const DEV_KEY = $escapedKey;
    const APP_ID = $escapedAppId;
    const PARENT_ID = $escapedParent;
    // Con drive.file, elegir la carpeta NO da acceso a su contenido, y el
    // selector en celulares no deja marcar varios archivos a la vez: se pide
    // cada archivo en una vuelta. Los obligatorios son los que BoxHome
    // necesita para editar; los otros evitan duplicados en la carpeta.
    const STEPS = [
      { name: 'inventario.db', label: 'inventario.db', required: true },
      { name: 'inventario.db.lock', label: 'inventario.db.lock', required: true },
      { name: 'fotos', label: 'carpeta fotos', required: false },
      { name: 'inventario.db.bak', label: 'inventario.db.bak', required: false },
    ];
    const picked = new Map();
    let folderId = PARENT_ID;
    let finished = false;
    const openBtn = document.getElementById('open');
    const cancelBtn = document.getElementById('cancel');
    const statusEl = document.getElementById('status');
    const stepsEl = document.getElementById('steps');

    const nextStep = () => STEPS.find(st => !picked.has(st.name));
    const requiredDone = () => STEPS.every(st => !st.required || picked.has(st.name));

    function render() {
      stepsEl.innerHTML = '';
      const next = nextStep();
      for (const st of STEPS) {
        const li = document.createElement('li');
        const done = picked.has(st.name);
        li.className = done ? 'done' : (st === next ? 'next' : '');
        li.innerHTML = '<span class="mark">' + (done ? '✓' : '○') + '</span><b></b>' +
          (st.required ? '' : ' <span class="opt">(si aparece)</span>');
        li.querySelector('b').textContent = st.label;
        stepsEl.appendChild(li);
      }
      if (next && !openBtn.disabled) openBtn.textContent = 'Tocá ' + next.label;
    }

    async function postResult(body) {
      await fetch('/picker-result', {
        method: 'POST',
        headers: {'Content-Type': 'application/json'},
        body: JSON.stringify(body)
      });
    }

    async function finish() {
      if (finished) return;
      finished = true;
      await postResult({
        folderId,
        folderName: 'Inventario Compartido',
        fileIds: Array.from(picked.values()),
      });
      openBtn.style.display = 'none';
      cancelBtn.style.display = 'none';
      const done = 'Listo: seleccionaste ' + Array.from(picked.keys()).join(', ') + '. ';
      if (/Android|iPhone|iPad/i.test(navigator.userAgent || '')) {
        statusEl.textContent = done + 'Volviendo a BoxHome…';
        setTimeout(() => { window.location.href = 'boxhome://oauth-return'; }, 250);
      } else {
        statusEl.textContent = done + 'Ya podés cerrar esta pestaña y volver a BoxHome.';
      }
    }

    function launchPicker() {
      const next = nextStep();
      if (!next) { finish(); return; }
      statusEl.textContent = '';
      const sharedFoldersView = new google.picker.DocsView(google.picker.ViewId.FOLDERS)
        .setIncludeFolders(true)
        .setSelectFolderEnabled(true)
        .setOwnedByMe(false)
        .setMode(google.picker.DocsViewMode.LIST)
        .setLabel('Compartidos');

      let builder = new google.picker.PickerBuilder()
        .setOAuthToken(TOKEN)
        .setDeveloperKey(DEV_KEY)
        .setLocale('es-419')
        .enableFeature(google.picker.Feature.MULTISELECT_ENABLED)
        .setTitle('Tocá ' + next.label + ' y después Seleccionar');
      if (PARENT_ID) {
        builder = builder.addView(
          new google.picker.DocsView(google.picker.ViewId.DOCS)
            .setParent(PARENT_ID)
            .setIncludeFolders(true)
            .setSelectFolderEnabled(true)
            .setMode(google.picker.DocsViewMode.LIST)
            .setLabel('Inventario'));
      }
      builder = builder.addView(sharedFoldersView).setCallback((data) => {
        if (data.action === google.picker.Action.PICKED) {
          for (const d of (data.docs || [])) {
            picked.set(d.name || d.id, d.id);
            if (d.name === 'inventario.db' && d.parentId && !folderId) folderId = d.parentId;
          }
          render();
          const names = (data.docs || []).map(d => d.name || d.id).join(', ');
          if (names) statusEl.textContent = '✓ Seleccionaste ' + names + '.';
          if (nextStep()) {
            setTimeout(launchPicker, 350);
          } else {
            finish();
          }
        } else if (data.action === google.picker.Action.CANCEL) {
          if (requiredDone()) {
            finish();
            return;
          }
          const missing = STEPS.filter(st => st.required && !picked.has(st.name)).map(st => st.label);
          statusEl.textContent = 'Falta: ' + missing.join(', ') + '. Tocá el botón para seguir.';
        }
      });
      if (APP_ID) builder = builder.setAppId(APP_ID);
      builder.build().setVisible(true);
    }

    openBtn.addEventListener('click', launchPicker);
    cancelBtn.addEventListener('click', async () => {
      if (finished) return;
      finished = true;
      await postResult({ cancelled: true });
      openBtn.style.display = 'none';
      cancelBtn.style.display = 'none';
      statusEl.textContent = 'Cancelado. Volvé a BoxHome para intentarlo de nuevo.';
    });
    render();
    gapi.load('picker', { callback: () => {
      openBtn.disabled = false;
      render();
    }});
  </script>
</body>
</html>
''';
  }
}
