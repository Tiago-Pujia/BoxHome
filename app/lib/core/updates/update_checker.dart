import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'app_version.dart';

/// Repositorio público donde se publican las versiones de BoxHome.
const String kBoxHomeRepository = 'Tiago-Pujia/BoxHome';

/// Sitio informativo y de descarga (GitHub Pages, `site/`).
final Uri kBoxHomeSiteUrl = Uri.parse('https://tiago-pujia.github.io/BoxHome/');

/// Página de descargas (también es el destino si no hay un archivo para
/// la plataforma actual).
final Uri kBoxHomeReleasesPage = Uri.parse(
  'https://github.com/$kBoxHomeRepository/releases/latest',
);

/// Plataforma para elegir el archivo de descarga adecuado.
enum UpdatePlatform { android, windows, windowsArm64, linux, other }

/// Versión publicada en GitHub Releases.
class ReleaseInfo {
  const ReleaseInfo({
    required this.version,
    required this.pageUrl,
    this.downloadUrl,
    this.publishedAt,
  });

  final AppVersion version;

  /// Página de la release (notas de la versión y todos los archivos).
  final Uri pageUrl;

  /// Descarga directa para esta plataforma, si la hay (`.apk` universal en
  /// Android, instalador `.exe` de la arquitectura en Windows). En Linux
  /// depende de la distribución, así que se abre la página de la release.
  final Uri? downloadUrl;

  final DateTime? publishedAt;

  /// Destino del botón "Descargar": el archivo directo o la página.
  Uri get bestUrl => downloadUrl ?? pageUrl;

  /// Interpreta la respuesta de `GET /repos/{repo}/releases/latest`.
  /// Devuelve `null` si es un borrador o el tag no es una versión válida.
  static ReleaseInfo? fromGitHubJson(
    Map<String, dynamic> json, {
    required UpdatePlatform platform,
  }) {
    if (json['draft'] == true) return null;
    final version = AppVersion.tryParse((json['tag_name'] as String?) ?? '');
    if (version == null) return null;
    final page = Uri.tryParse((json['html_url'] as String?) ?? '');

    Uri? download;
    final assets = (json['assets'] as List?) ?? const [];
    for (final raw in assets) {
      if (raw is! Map) continue;
      final name = ((raw['name'] as String?) ?? '').toLowerCase();
      final url = raw['browser_download_url'] as String?;
      if (url == null) continue;
      final matches = switch (platform) {
        // El universal (`-android.apk`) sirve en ARM64, ARMv7 y x86_64.
        UpdatePlatform.android => name.endsWith('-android.apk'),
        UpdatePlatform.windows =>
          name.endsWith('.exe') && name.contains('windows-x64'),
        UpdatePlatform.windowsArm64 =>
          name.endsWith('.exe') && name.contains('windows-arm64'),
        UpdatePlatform.linux || UpdatePlatform.other => false,
      };
      if (matches) {
        download = Uri.tryParse(url);
        break;
      }
    }

    return ReleaseInfo(
      version: version,
      pageUrl: page ?? kBoxHomeReleasesPage,
      downloadUrl: download,
      publishedAt: DateTime.tryParse((json['published_at'] as String?) ?? ''),
    );
  }
}

/// Fuente de la última versión publicada. Los tests inyectan una falsa para
/// no salir a la red.
abstract class UpdateChecker {
  /// Última release estable publicada. Lanza [UpdateCheckException] si no se
  /// pudo consultar.
  Future<ReleaseInfo> fetchLatestRelease();
}

class UpdateCheckException implements Exception {
  const UpdateCheckException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Consulta la API pública de GitHub (sin autenticación ni datos del
/// inventario: solo pide la última release del repositorio).
class GitHubReleasesUpdateChecker implements UpdateChecker {
  GitHubReleasesUpdateChecker({
    required this.platform,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 10),
  }) : _http = httpClient ?? http.Client();

  final UpdatePlatform platform;
  final http.Client _http;
  final Duration timeout;

  static final Uri _latestEndpoint = Uri.parse(
    'https://api.github.com/repos/$kBoxHomeRepository/releases/latest',
  );

  @override
  Future<ReleaseInfo> fetchLatestRelease() async {
    final http.Response response;
    try {
      response = await _http
          .get(
            _latestEndpoint,
            headers: const {
              'Accept': 'application/vnd.github+json',
              'X-GitHub-Api-Version': '2022-11-28',
              'User-Agent': 'BoxHome-update-checker',
            },
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const UpdateCheckException('GitHub no respondió a tiempo.');
    } catch (_) {
      throw const UpdateCheckException('No se pudo conectar con GitHub.');
    }

    if (response.statusCode == 404) {
      throw const UpdateCheckException(
        'Todavía no hay versiones publicadas en GitHub Releases.',
      );
    }
    if (response.statusCode != 200) {
      throw UpdateCheckException(
        'GitHub respondió con un error (${response.statusCode}).',
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const UpdateCheckException('Respuesta inválida de GitHub.');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const UpdateCheckException('Respuesta inválida de GitHub.');
    }
    final release = ReleaseInfo.fromGitHubJson(decoded, platform: platform);
    if (release == null) {
      throw const UpdateCheckException(
        'La última release no tiene un número de versión válido.',
      );
    }
    return release;
  }
}
