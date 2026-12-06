import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:zxing2/qrcode.dart';

class QrDecodeException implements Exception {
  const QrDecodeException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Decodificador QR puro en Dart basado en `zxing2` + `image`, apto para leer
/// códigos QR desde capturas o archivos de imagen en Android, Windows y Linux.
abstract final class QrImageDecoder {
  static String decodeFromImageBytes(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw const QrDecodeException(
        'No se pudo abrir la imagen seleccionada.',
      );
    }

    final oriented = img.bakeOrientation(decoded);
    final argbPixels = Int32List(oriented.width * oriented.height);
    var idx = 0;
    for (var y = 0; y < oriented.height; y++) {
      for (var x = 0; x < oriented.width; x++) {
        final px = oriented.getPixel(x, y);
        final r = px.r.toInt() & 0xFF;
        final g = px.g.toInt() & 0xFF;
        final b = px.b.toInt() & 0xFF;
        argbPixels[idx++] = (0xFF << 24) | (r << 16) | (g << 8) | b;
      }
    }

    final source = RGBLuminanceSource(
      oriented.width,
      oriented.height,
      argbPixels,
    );
    final reader = QRCodeReader();

    try {
      final result = reader.decode(BinaryBitmap(HybridBinarizer(source)));
      final text = result.text.trim();
      if (text.isNotEmpty) return text;
    } catch (_) {
      // Intentar binarizador alternativo ante alto contraste o bordes ajustados
    }

    try {
      final fallback = reader.decode(
        BinaryBitmap(GlobalHistogramBinarizer(source)),
      );
      final text = fallback.text.trim();
      if (text.isNotEmpty) return text;
    } catch (_) {
      // Sin QR legible
    }

    throw const QrDecodeException(
      'No se detectó ningún código QR legible en la imagen.',
    );
  }
}
