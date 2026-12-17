import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../theme/boxhome_tokens.dart';

/// Generador QR puro en Dart (ISO/IEC 18004, modo Byte, ECC Nivel M, V1–V8),
/// portado fielmente desde `prototipo/js/qr.js` sin dependencias externas.
class BoxHomeQrMatrix {
  const BoxHomeQrMatrix({required this.size, required this.modules});

  final int size;
  final List<Uint8List> modules;

  bool isDark(int row, int col) => modules[row][col] != 0;
}

class _QrVersionSpec {
  const _QrVersionSpec({
    required this.size,
    required this.totalData,
    required this.blocks,
    required this.dataPerBlock,
    required this.ecPerBlock,
    required this.rem,
    required this.align,
  });

  final int size;
  final int totalData;
  final int blocks;
  final int dataPerBlock;
  final int ecPerBlock;
  final int rem;
  final List<int> align;
}

abstract final class BoxHomeQr {
  static final Uint8List _gfExp = Uint8List(512);
  static final Uint8List _gfLog = Uint8List(256);
  static bool _gfReady = false;

  static const List<_QrVersionSpec?> _versions = [
    null,
    _QrVersionSpec(
      size: 21,
      totalData: 16,
      blocks: 1,
      dataPerBlock: 16,
      ecPerBlock: 10,
      rem: 0,
      align: [],
    ),
    _QrVersionSpec(
      size: 25,
      totalData: 28,
      blocks: 1,
      dataPerBlock: 28,
      ecPerBlock: 16,
      rem: 7,
      align: [6, 18],
    ),
    _QrVersionSpec(
      size: 29,
      totalData: 44,
      blocks: 1,
      dataPerBlock: 44,
      ecPerBlock: 26,
      rem: 7,
      align: [6, 22],
    ),
    _QrVersionSpec(
      size: 33,
      totalData: 64,
      blocks: 2,
      dataPerBlock: 32,
      ecPerBlock: 18,
      rem: 7,
      align: [6, 26],
    ),
    _QrVersionSpec(
      size: 37,
      totalData: 86,
      blocks: 2,
      dataPerBlock: 43,
      ecPerBlock: 24,
      rem: 7,
      align: [6, 30],
    ),
    _QrVersionSpec(
      size: 41,
      totalData: 108,
      blocks: 4,
      dataPerBlock: 27,
      ecPerBlock: 16,
      rem: 7,
      align: [6, 34],
    ),
  ];

  static void _ensureGf() {
    if (_gfReady) return;
    var x = 1;
    for (var i = 0; i < 255; i++) {
      _gfExp[i] = x;
      _gfLog[x] = i;
      x <<= 1;
      if ((x & 0x100) != 0) x ^= 0x11d;
    }
    for (var j = 255; j < 512; j++) {
      _gfExp[j] = _gfExp[j - 255];
    }
    _gfReady = true;
  }

  static int _gfMul(int a, int b) {
    if (a == 0 || b == 0) return 0;
    return _gfExp[_gfLog[a] + _gfLog[b]];
  }

  static List<int> _rsGeneratorPoly(int degree) {
    var poly = <int>[1];
    for (var i = 0; i < degree; i++) {
      final next = List<int>.filled(poly.length + 1, 0);
      final factor = _gfExp[i];
      for (var j = 0; j < poly.length; j++) {
        next[j] ^= poly[j];
        next[j + 1] ^= _gfMul(poly[j], factor);
      }
      poly = next;
    }
    return poly;
  }

  static List<int> _rsCompute(List<int> data, int ecCount) {
    final gen = _rsGeneratorPoly(ecCount);
    final res = List<int>.from(data)..addAll(List<int>.filled(ecCount, 0));
    for (var i = 0; i < data.length; i++) {
      final coef = res[i];
      if (coef != 0) {
        for (var j = 0; j < gen.length; j++) {
          res[i + j] ^= _gfMul(gen[j], coef);
        }
      }
    }
    return res.sublist(data.length);
  }

  static void _pushBits(List<int> bits, int val, int len) {
    for (var i = len - 1; i >= 0; i--) {
      bits.add((val >> i) & 1);
    }
  }

  static ({_QrVersionSpec spec, List<int> bits}) _buildCodewords(String text) {
    _ensureGf();
    var bytes = utf8.encode(text);
    var version = 0;
    for (var v = 1; v < _versions.length; v++) {
      if (bytes.length + 2 <= _versions[v]!.totalData) {
        version = v;
        break;
      }
    }
    if (version == 0) {
      version = 6;
      bytes = bytes.sublist(0, _versions[6]!.totalData - 2);
    }
    final spec = _versions[version]!;
    final bits = <int>[];
    _pushBits(bits, 0x4, 4);
    _pushBits(bits, bytes.length, 8);
    for (final byte in bytes) {
      _pushBits(bits, byte, 8);
    }

    final capacityBits = spec.totalData * 8;
    final termLen = math.min(4, capacityBits - bits.length);
    for (var t = 0; t < termLen; t++) {
      bits.add(0);
    }
    while (bits.length % 8 != 0) {
      bits.add(0);
    }

    const padBytes = [0xec, 0x11];
    var p = 0;
    while (bits.length < capacityBits) {
      _pushBits(bits, padBytes[p % 2], 8);
      p++;
    }

    final dataCodewords = <int>[];
    for (var b = 0; b < bits.length; b += 8) {
      var byteVal = 0;
      for (var k = 0; k < 8; k++) {
        byteVal = (byteVal << 1) | bits[b + k];
      }
      dataCodewords.add(byteVal);
    }

    final dataBlocks = <List<int>>[];
    final ecBlocks = <List<int>>[];
    var offset = 0;
    for (var blk = 0; blk < spec.blocks; blk++) {
      final slice = dataCodewords.sublist(offset, offset + spec.dataPerBlock);
      offset += spec.dataPerBlock;
      dataBlocks.add(slice);
      ecBlocks.add(_rsCompute(slice, spec.ecPerBlock));
    }

    final finalBits = <int>[];
    for (var di = 0; di < spec.dataPerBlock; di++) {
      for (var db = 0; db < spec.blocks; db++) {
        _pushBits(finalBits, dataBlocks[db][di], 8);
      }
    }
    for (var ei = 0; ei < spec.ecPerBlock; ei++) {
      for (var eb = 0; eb < spec.blocks; eb++) {
        _pushBits(finalBits, ecBlocks[eb][ei], 8);
      }
    }
    for (var r = 0; r < spec.rem; r++) {
      finalBits.add(0);
    }
    return (spec: spec, bits: finalBits);
  }

  static BoxHomeQrMatrix encode(String text) {
    final payload = _buildCodewords(text);
    final size = payload.spec.size;
    final baseModules = List<Uint8List>.generate(size, (_) => Uint8List(size));
    final fixed = List<Uint8List>.generate(size, (_) => Uint8List(size));

    void setMod(int r, int c, bool dark, bool isFixed) {
      if (r < 0 || c < 0 || r >= size || c >= size) return;
      baseModules[r][c] = dark ? 1 : 0;
      if (isFixed) fixed[r][c] = 1;
    }

    void drawFinder(int top, int left) {
      for (var r = -1; r <= 7; r++) {
        for (var c = -1; c <= 7; c++) {
          final rr = top + r;
          final cc = left + c;
          if (rr < 0 || cc < 0 || rr >= size || cc >= size) continue;
          final inOuter = r >= 0 && r <= 6 && c >= 0 && c <= 6;
          final isBorder = r == 0 || r == 6 || c == 0 || c == 6;
          final isCenter = r >= 2 && r <= 4 && c >= 2 && c <= 4;
          setMod(rr, cc, inOuter && (isBorder || isCenter), true);
        }
      }
    }

    void drawAlignment(int cr, int cc) {
      for (var r = -2; r <= 2; r++) {
        for (var c = -2; c <= 2; c++) {
          final dark = r.abs() == 2 || c.abs() == 2 || (r == 0 && c == 0);
          setMod(cr + r, cc + c, dark, true);
        }
      }
    }

    drawFinder(0, 0);
    drawFinder(0, size - 7);
    drawFinder(size - 7, 0);

    for (var i = 8; i < size - 8; i++) {
      setMod(6, i, i.isEven, true);
      setMod(i, 6, i.isEven, true);
    }

    if (payload.spec.align.length >= 2) {
      final a0 = payload.spec.align[0];
      final a1 = payload.spec.align[1];
      final coords = [
        [a0, a0],
        [a0, a1],
        [a1, a0],
        [a1, a1],
      ];
      for (final pair in coords) {
        if (fixed[pair[0]][pair[1]] == 0) {
          drawAlignment(pair[0], pair[1]);
        }
      }
    }

    setMod(size - 8, 8, true, true);

    for (var j = 0; j < 9; j++) {
      if (j != 6) {
        if (fixed[8][j] == 0) fixed[8][j] = 1;
        if (fixed[j][8] == 0) fixed[j][8] = 1;
      }
    }
    for (var m = 0; m < 8; m++) {
      if (fixed[8][size - 1 - m] == 0) fixed[8][size - 1 - m] = 1;
      if (fixed[size - 1 - m][8] == 0) fixed[size - 1 - m][8] = 1;
    }

    var bitIdx = 0;
    var upward = true;
    for (var col = size - 1; col >= 1; col -= 2) {
      if (col == 6) col--;
      for (var step = 0; step < size; step++) {
        final r = upward ? size - 1 - step : step;
        for (var dx = 0; dx < 2; dx++) {
          final c = col - dx;
          if (fixed[r][c] == 0) {
            baseModules[r][c] = bitIdx < payload.bits.length
                ? payload.bits[bitIdx++]
                : 0;
          }
        }
      }
      upward = !upward;
    }

    List<Uint8List>? bestModules;
    var bestScore = 1 << 30;
    for (var mask = 0; mask < 8; mask++) {
      final candidate = _applyMask(baseModules, fixed, size, mask);
      final score = _penaltyScore(candidate, size);
      if (score < bestScore) {
        bestScore = score;
        bestModules = candidate;
      }
    }
    return BoxHomeQrMatrix(size: size, modules: bestModules!);
  }

  static bool _maskCondition(int mask, int r, int c) {
    return switch (mask) {
      0 => (r + c) % 2 == 0,
      1 => r % 2 == 0,
      2 => c % 3 == 0,
      3 => (r + c) % 3 == 0,
      4 => ((r ~/ 2) + (c ~/ 3)) % 2 == 0,
      5 => ((r * c) % 2) + ((r * c) % 3) == 0,
      6 => (((r * c) % 2) + ((r * c) % 3)) % 2 == 0,
      7 => (((r + c) % 2) + ((r * c) % 3)) % 2 == 0,
      _ => false,
    };
  }

  static int _formatBitsForMask(int mask) {
    final data = mask;
    var rem = data << 10;
    const poly = 0x537;
    for (var i = 14; i >= 10; i--) {
      if (((rem >> i) & 1) != 0) {
        rem ^= poly << (i - 10);
      }
    }
    return ((data << 10) | rem) ^ 0x5412;
  }

  static List<Uint8List> _applyMask(
    List<Uint8List> baseModules,
    List<Uint8List> fixed,
    int size,
    int mask,
  ) {
    final out = List<Uint8List>.generate(size, (_) => Uint8List(size));
    for (var r = 0; r < size; r++) {
      for (var c = 0; c < size; c++) {
        var v = baseModules[r][c];
        if (fixed[r][c] == 0 && _maskCondition(mask, r, c)) {
          v ^= 1;
        }
        out[r][c] = v;
      }
    }

    final fmt = _formatBitsForMask(mask);
    for (var i = 0; i < 15; i++) {
      final bit = (fmt >> i) & 1;
      if (i < 6) {
        out[i][8] = bit;
      } else if (i < 8) {
        out[i + 1][8] = bit;
      } else {
        out[size - 15 + i][8] = bit;
      }

      if (i < 8) {
        out[8][size - 1 - i] = bit;
      } else if (i < 9) {
        out[8][7] = bit;
      } else {
        out[8][14 - i] = bit;
      }
    }
    return out;
  }

  static int _penaltyScore(List<Uint8List> m, int size) {
    var score = 0;
    var darkCount = 0;
    for (var r = 0; r < size; r++) {
      var runR = 1;
      var runC = 1;
      for (var c = 0; c < size; c++) {
        if (m[r][c] != 0) darkCount++;
        if (c > 0) {
          if (m[r][c] == m[r][c - 1]) {
            runR++;
          } else {
            if (runR >= 5) score += 3 + (runR - 5);
            runR = 1;
          }
          if (m[c][r] == m[c - 1][r]) {
            runC++;
          } else {
            if (runC >= 5) score += 3 + (runC - 5);
            runC = 1;
          }
        }
      }
      if (runR >= 5) score += 3 + (runR - 5);
      if (runC >= 5) score += 3 + (runC - 5);
    }

    for (var r2 = 0; r2 < size - 1; r2++) {
      for (var c2 = 0; c2 < size - 1; c2++) {
        final v = m[r2][c2];
        if (v == m[r2][c2 + 1] &&
            v == m[r2 + 1][c2] &&
            v == m[r2 + 1][c2 + 1]) {
          score += 3;
        }
      }
    }

    final pct = (darkCount * 100) / (size * size);
    final prev5 = (pct / 5).floor() * 5;
    final next5 = prev5 + 5;
    score +=
        math.min((prev5 - 50).abs() ~/ 5, (next5 - 50).abs() ~/ 5) * 10;
    return score;
  }

  /// Renderiza el código QR a una imagen PNG nítida (`Uint8List`) para exportar
  /// o compartir la invitación de carpeta (`RF-08`).
  static Uint8List renderPngBytes(
    String data, {
    int targetSizePx = 512,
    int marginModules = 3,
  }) {
    final matrix = encode(data);
    final totalModules = matrix.size + (marginModules * 2);
    final scale = math.max(4, (targetSizePx / totalModules).floor());
    final imgSize = totalModules * scale;

    final canvas = img.Image(width: imgSize, height: imgSize);
    img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
    final dark = img.ColorRgb8(15, 23, 42);

    for (var r = 0; r < matrix.size; r++) {
      for (var c = 0; c < matrix.size; c++) {
        if (matrix.isDark(r, c)) {
          final x1 = (c + marginModules) * scale;
          final y1 = (r + marginModules) * scale;
          img.fillRect(
            canvas,
            x1: x1,
            y1: y1,
            x2: x1 + scale - 1,
            y2: y1 + scale - 1,
            color: dark,
          );
        }
      }
    }
    return Uint8List.fromList(img.encodePng(canvas));
  }
}

/// Widget de renderizado nítido (`CustomPaint`) para códigos QR de BoxHome.
class BoxHomeQrView extends StatelessWidget {
  const BoxHomeQrView({
    super.key,
    required this.data,
    this.size = 118,
    this.marginModules = 2,
    this.foregroundColor = BoxHomeFixedColors.slate900,
    this.backgroundColor = BoxHomeFixedColors.surface,
  });

  final String data;
  final double size;
  final int marginModules;
  final Color foregroundColor;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    final matrix = BoxHomeQr.encode(data);
    return Semantics(
      label: 'Código QR para $data',
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _BoxHomeQrPainter(
            matrix: matrix,
            marginModules: marginModules,
            foregroundColor: foregroundColor,
            backgroundColor: backgroundColor,
          ),
        ),
      ),
    );
  }
}

class _BoxHomeQrPainter extends CustomPainter {
  const _BoxHomeQrPainter({
    required this.matrix,
    required this.marginModules,
    required this.foregroundColor,
    required this.backgroundColor,
  });

  final BoxHomeQrMatrix matrix;
  final int marginModules;
  final Color foregroundColor;
  final Color backgroundColor;

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = backgroundColor;
    canvas.drawRect(Offset.zero & size, bgPaint);

    final total = matrix.size + (marginModules * 2);
    final cell = math.min(size.width, size.height) / total;
    final fgPaint = Paint()
      ..color = foregroundColor
      ..isAntiAlias = false;

    for (var r = 0; r < matrix.size; r++) {
      for (var c = 0; c < matrix.size; c++) {
        if (matrix.isDark(r, c)) {
          final left = (c + marginModules) * cell;
          final top = (r + marginModules) * cell;
          canvas.drawRect(
            Rect.fromLTWH(left, top, cell + 0.35, cell + 0.35),
            fgPaint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BoxHomeQrPainter oldDelegate) {
    return oldDelegate.matrix != matrix ||
        oldDelegate.marginModules != marginModules ||
        oldDelegate.foregroundColor != foregroundColor ||
        oldDelegate.backgroundColor != backgroundColor;
  }
}
