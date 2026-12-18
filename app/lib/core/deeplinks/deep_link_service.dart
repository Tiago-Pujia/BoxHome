import 'dart:async';

import 'package:app_links/app_links.dart';

/// Fuente inyectable de enlaces profundos (`boxhome://...`) para producción y tests.
abstract interface class DeepLinkSource {
  Future<Uri?> getInitialLink();
  Stream<Uri> get uriStream;
}

class PlatformAppLinksSource implements DeepLinkSource {
  PlatformAppLinksSource([AppLinks? appLinks])
    : _appLinks = appLinks ?? AppLinks();

  final AppLinks _appLinks;

  @override
  Future<Uri?> getInitialLink() async {
    try {
      return await _appLinks.getInitialLink();
    } catch (_) {
      return null;
    }
  }

  @override
  Stream<Uri> get uriStream => _appLinks.uriLinkStream;
}

class ControllableDeepLinkSource implements DeepLinkSource {
  ControllableDeepLinkSource({this.initialUri});

  final Uri? initialUri;
  final StreamController<Uri> _controller = StreamController<Uri>.broadcast();

  @override
  Future<Uri?> getInitialLink() async => initialUri;

  @override
  Stream<Uri> get uriStream => _controller.stream;

  void emitLink(String rawUri) {
    _controller.add(Uri.parse(rawUri));
  }

  Future<void> close() => _controller.close();
}

/// Modelo estructurado de los dos esquemas oficiales de Deep Link de BoxHome:
/// - `boxhome://caja/<id_caja>[?folder=<id_carpeta_drive>&db=<id_inventario_db>]`
/// - `boxhome://conectar?folder=<id_carpeta_drive>[&db=<id_inventario_db>]`
sealed class BoxHomeDeepLinkTarget {
  const BoxHomeDeepLinkTarget();

  static final RegExp _idPattern = RegExp(r'^[a-zA-Z0-9_-]+$');

  static BoxHomeDeepLinkTarget? tryParse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    Uri? uri;
    try {
      uri = Uri.parse(trimmed);
    } catch (_) {
      return null;
    }
    if (uri.scheme.toLowerCase() != 'boxhome') return null;

    final host = uri.host.toLowerCase();
    if (host == 'caja') {
      final seg = uri.pathSegments.isNotEmpty ? uri.pathSegments.first : '';
      final id = int.tryParse(seg);
      if (id != null && id > 0) {
        final folder = uri.queryParameters['folder']?.trim() ?? '';
        final db = uri.queryParameters['db']?.trim() ?? '';
        final hasFolder = folder.isNotEmpty && _idPattern.hasMatch(folder);
        return OpenCajaDeepLink(
          id,
          folderId: hasFolder ? folder : null,
          dbFileId: hasFolder && _idPattern.hasMatch(db) ? db : null,
        );
      }
      return null;
    }

    if (host == 'conectar') {
      final idPattern = _idPattern;
      final folder = uri.queryParameters['folder']?.trim() ?? '';
      final db = uri.queryParameters['db']?.trim() ?? '';
      if (folder.isNotEmpty && idPattern.hasMatch(folder)) {
        return ConnectFolderDeepLink(
          folder,
          dbFileId: idPattern.hasMatch(db) ? db : null,
        );
      }
      return null;
    }

    if (host == 'oauth-return') {
      return const OAuthReturnDeepLink();
    }

    return null;
  }
}

final class OpenCajaDeepLink extends BoxHomeDeepLinkTarget {
  const OpenCajaDeepLink(this.idCaja, {this.folderId, this.dbFileId});

  final int idCaja;

  /// Inventario de la caja (lo traen las etiquetas nuevas): evita abrir la
  /// caja con el mismo número de otro inventario y permite abrirla sin cuenta.
  /// Falta en etiquetas viejas (`boxhome://caja/<id>`).
  final String? folderId;
  final String? dbFileId;
}

final class ConnectFolderDeepLink extends BoxHomeDeepLinkTarget {
  const ConnectFolderDeepLink(this.folderId, {this.dbFileId});

  final String folderId;

  /// `fileId` de `inventario.db`: permite la lectura sin cuenta por la URL
  /// pública de Drive, sin sesión ni Clave de API. Falta en QR viejos.
  final String? dbFileId;
}

/// Enlace auxiliar usado en Android tras finalizar OAuth / Google Picker en el
/// navegador para devolver BoxHome al primer plano antes de canjear el token.
final class OAuthReturnDeepLink extends BoxHomeDeepLinkTarget {
  const OAuthReturnDeepLink();
}

/// Coordinador de ciclo de vida para capturar `getInitialLink()`, `uriLinkStream`
/// y argumentos de línea de comandos (`boxhome boxhome://caja/14`) deduplicando
/// emisiones consecutivas idénticas en el arranque.
class DeepLinkCoordinator {
  DeepLinkCoordinator({
    required this.source,
    required this.onDeepLinkReceived,
    this.cliArguments = const [],
  });

  final DeepLinkSource source;
  final Future<void> Function(String rawUri) onDeepLinkReceived;
  final List<String> cliArguments;

  StreamSubscription<Uri>? _sub;
  String? _lastHandledUri;
  DateTime? _lastHandledAt;

  Future<void> start() async {
    // 1. Verificar argumentos CLI en escritorio (ej. `boxhome boxhome://caja/14`)
    for (final arg in cliArguments) {
      final trimmed = arg.trim();
      if (trimmed.toLowerCase().startsWith('boxhome://')) {
        await _dispatchDedup(trimmed);
      }
    }

    // 2. Verificar enlace inicial reportado por `app_links`
    final initial = await source.getInitialLink();
    if (initial != null) {
      await _dispatchDedup(initial.toString());
    }

    // 3. Suscribir enlaces entrantes con la app ya abierta
    _sub = source.uriStream.listen(
      (uri) => _dispatchDedup(uri.toString()),
      onError: (_) {},
    );
  }

  Future<void> _dispatchDedup(String rawUri) async {
    final normalized = rawUri.trim();
    if (normalized.isEmpty) return;
    final now = DateTime.now();
    if (_lastHandledUri == normalized &&
        _lastHandledAt != null &&
        now.difference(_lastHandledAt!) < const Duration(milliseconds: 800)) {
      return;
    }
    _lastHandledUri = normalized;
    _lastHandledAt = now;
    await onDeepLinkReceived(normalized);
  }

  Future<void> dispose() async {
    await _sub?.cancel();
    _sub = null;
  }
}
