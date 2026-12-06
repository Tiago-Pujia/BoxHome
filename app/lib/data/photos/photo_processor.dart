import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Parámetros oficiales de optimización fotográfica (`docs/arquitectura.md` §4).
const int kMaxPhotoDimensionPx = 1600;
const int kPhotoJpegQuality = 80;
const int kMaxPhotosPerProduct = 8;

class InvalidPhotoException implements Exception {
  const InvalidPhotoException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ProcessedPhotoResult {
  const ProcessedPhotoResult({
    required this.jpegBytes,
    required this.width,
    required this.height,
    required this.originalFilename,
  });

  final Uint8List jpegBytes;
  final int width;
  final int height;
  final String originalFilename;

  int get sizeKb => math.max(1, (jpegBytes.lengthInBytes / 1024).round());

  String get dimensionsSummary =>
      '$width×$height · JPEG $kPhotoJpegQuality%';
}

/// Procesador puro en Dart para redimensionar imágenes a un máximo de `1600 px`
/// en su lado mayor (respetando orientación EXIF y relación de aspecto sin
/// agrandar imágenes pequeñas) y comprimirlas en formato JPEG al `80%`.
abstract final class PhotoProcessor {
  static Future<ProcessedPhotoResult> compressBytes(
    Uint8List sourceBytes, {
    String originalFilename = 'foto.jpg',
    int maxDimension = kMaxPhotoDimensionPx,
    int quality = kPhotoJpegQuality,
  }) {
    return Isolate.run(
      () => compressBytesSync(
        sourceBytes,
        originalFilename: originalFilename,
        maxDimension: maxDimension,
        quality: quality,
      ),
    );
  }

  static ProcessedPhotoResult compressBytesSync(
    Uint8List sourceBytes, {
    String originalFilename = 'foto.jpg',
    int maxDimension = kMaxPhotoDimensionPx,
    int quality = kPhotoJpegQuality,
  }) {
    if (sourceBytes.isEmpty) {
      throw const InvalidPhotoException('El archivo de imagen está vacío.');
    }

    final decoded = img.decodeImage(sourceBytes);
    if (decoded == null) {
      throw const InvalidPhotoException(
        'Formato de imagen no soportado. Elegí una foto JPG, PNG o WebP válida.',
      );
    }

    final oriented = img.bakeOrientation(decoded);
    final srcW = oriented.width;
    final srcH = oriented.height;
    final longestSide = math.max(srcW, srcH);

    final img.Image target;
    if (longestSide > maxDimension) {
      final int dstW;
      final int dstH;
      if (srcW >= srcH) {
        dstW = maxDimension;
        dstH = math.max(1, ((srcH * maxDimension) / srcW).round());
      } else {
        dstH = maxDimension;
        dstW = math.max(1, ((srcW * maxDimension) / srcH).round());
      }
      target = img.copyResize(
        oriented,
        width: dstW,
        height: dstH,
        interpolation: img.Interpolation.average,
      );
    } else {
      target = oriented;
    }

    final encoded = img.encodeJpg(target, quality: quality);
    return ProcessedPhotoResult(
      jpegBytes: Uint8List.fromList(encoded),
      width: target.width,
      height: target.height,
      originalFilename: _normalizeJpgFilename(originalFilename),
    );
  }

  /// Genera una fotografía JPEG real (`960×600`, JPEG `80%`) para pruebas
  /// locales y demostración sin requerir archivos externos.
  static ProcessedPhotoResult generateSamplePhotoSync({
    String scene = 'generic',
    String filename = 'muestra_boxhome.jpg',
  }) {
    final canvas = img.Image(width: 960, height: 600);
    // Fondo claro Slate-50 (#F8FAFC) y piso Slate-200 (#E2E8F0)
    img.fill(canvas, color: img.ColorRgb8(248, 250, 252));
    img.fillRect(
      canvas,
      x1: 0,
      y1: 440,
      x2: 960,
      y2: 600,
      color: img.ColorRgb8(226, 232, 240),
    );

    // Cuerpo de caja Slate-800 (#1E293B)
    img.fillRect(
      canvas,
      x1: 260,
      y1: 170,
      x2: 700,
      y2: 460,
      radius: 22,
      color: img.ColorRgb8(30, 41, 59),
    );

    // Tapa según escena
    final lidColor = switch (scene) {
      'christmas_box' => img.ColorRgb8(220, 38, 38),
      'lights' => img.ColorRgb8(245, 158, 11),
      'tools' => img.ColorRgb8(2, 132, 199),
      'archived_item' => img.ColorRgb8(100, 116, 139),
      _ => img.ColorRgb8(5, 150, 105),
    };
    img.fillRect(
      canvas,
      x1: 236,
      y1: 136,
      x2: 724,
      y2: 196,
      radius: 16,
      color: lidColor,
    );

    // Etiqueta frontal blanca con detalle Kraft Ámbar
    img.fillRect(
      canvas,
      x1: 365,
      y1: 255,
      x2: 595,
      y2: 375,
      radius: 14,
      color: img.ColorRgb8(255, 255, 255),
    );
    img.fillRect(
      canvas,
      x1: 388,
      y1: 278,
      x2: 456,
      y2: 346,
      radius: 8,
      color: img.ColorRgb8(15, 23, 42),
    );
    img.fillRect(
      canvas,
      x1: 474,
      y1: 284,
      x2: 572,
      y2: 306,
      radius: 6,
      color: img.ColorRgb8(217, 119, 6),
    );
    img.fillRect(
      canvas,
      x1: 474,
      y1: 320,
      x2: 552,
      y2: 338,
      radius: 5,
      color: img.ColorRgb8(148, 163, 184),
    );

    final encoded = img.encodeJpg(canvas, quality: kPhotoJpegQuality);
    return ProcessedPhotoResult(
      jpegBytes: Uint8List.fromList(encoded),
      width: canvas.width,
      height: canvas.height,
      originalFilename: _normalizeJpgFilename(filename),
    );
  }

  static String _normalizeJpgFilename(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'foto.jpg';
    final base = trimmed.replaceAll(RegExp(r'\.[^.]+$'), '');
    final safe = base
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    final stem = safe.isEmpty
        ? 'foto'
        : (safe.length > 36 ? safe.substring(0, 36) : safe);
    return '$stem.jpg';
  }
}
