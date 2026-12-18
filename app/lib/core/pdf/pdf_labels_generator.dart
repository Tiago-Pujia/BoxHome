import 'dart:io';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../qr/boxhome_qr.dart';

class PdfLabelBoxEntry {
  const PdfLabelBoxEntry({
    required this.idCaja,
    required this.nombre,
    this.ubicacion,
    this.copies = 1,
    this.qrUri,
  });

  final int idCaja;
  final String nombre;
  final String? ubicacion;
  final int copies;

  /// Enlace completo para el QR (con `folder` y `db` del inventario). Si falta,
  /// el QR lleva el enlace corto.
  final String? qrUri;

  /// Enlace corto, legible, que se imprime debajo del QR.
  String get deepLinkUri => 'boxhome://caja/$idCaja';

  String get qrData => qrUri ?? deepLinkUri;
}

class PdfLabelsJob {
  const PdfLabelsJob({
    required this.paper,
    required this.template,
    required this.entries,
    this.includeLocation = true,
  });

  /// `'a4'` | `'letter'` | `'thermal57'`
  final String paper;

  /// `'2x4'` | `'3x7'` | `'1x1'` (ignorado cuando `paper == 'thermal57'`)
  final String template;

  final List<PdfLabelBoxEntry> entries;
  final bool includeLocation;
}

/// Generador vectorial de etiquetas PDF listas para imprimir (`RF-05`):
/// - Hojas **A4 (`210 × 297 mm`)** y **Carta (`215.9 × 279.4 mm`)** en plantillas
///   `2 × 4` (8 por hoja), `3 × 7` (21 por hoja) y `1 × 1` (etiqueta grande).
/// - Rollo continuo para **mini impresora térmica portátil (`57 mm`)** en alto
///   contraste blanco y negro (1 etiqueta por corte).
abstract final class PdfLabelsGenerator {
  static pw.Font? _firaRegular;
  static pw.Font? _firaBold;
  static pw.Font? _monoBold;

  static const PdfColor _slate900 = PdfColor.fromInt(0xFF0F172A);
  static const PdfColor _slate600 = PdfColor.fromInt(0xFF475569);
  static const PdfColor _slate500 = PdfColor.fromInt(0xFF64748B);
  static const PdfColor _slate400 = PdfColor.fromInt(0xFF94A3B8);
  static const PdfColor _slate200 = PdfColor.fromInt(0xFFE2E8F0);
  static const PdfColor _amber700 = PdfColor.fromInt(0xFFB45309);
  static const PdfColor _amber500 = PdfColor.fromInt(0xFFF59E0B);
  static const PdfColor _amber100 = PdfColor.fromInt(0xFFFEF3C7);
  static const PdfColor _red500 = PdfColor.fromInt(0xFFEF4444);

  static Future<ByteData> _loadFontAssetOrDisk(String assetPath) async {
    try {
      return await rootBundle.load(assetPath);
    } catch (_) {
      final localCandidates = [
        File(assetPath),
        File('app/$assetPath'),
      ];
      for (final f in localCandidates) {
        if (f.existsSync()) {
          final bytes = await f.readAsBytes();
          return ByteData.sublistView(bytes);
        }
      }
      rethrow;
    }
  }

  static Future<(pw.Font regular, pw.Font bold, pw.Font monoBold)>
  _loadFonts() async {
    if (_firaRegular != null && _firaBold != null && _monoBold != null) {
      return (_firaRegular!, _firaBold!, _monoBold!);
    }
    final regData = await _loadFontAssetOrDisk(
      'assets/fonts/FiraSans-Regular.ttf',
    );
    final boldData = await _loadFontAssetOrDisk(
      'assets/fonts/FiraSans-Bold.ttf',
    );
    final monoData = await _loadFontAssetOrDisk(
      'assets/fonts/DejaVuSansMono-Bold.ttf',
    );
    _firaRegular = pw.Font.ttf(regData);
    _firaBold = pw.Font.ttf(boldData);
    _monoBold = pw.Font.ttf(monoData);
    return (_firaRegular!, _firaBold!, _monoBold!);
  }

  static List<PdfLabelBoxEntry> expandEntries(List<PdfLabelBoxEntry> entries) {
    final flat = <PdfLabelBoxEntry>[];
    for (final e in entries) {
      final count = e.copies.clamp(1, 50);
      for (var i = 0; i < count; i++) {
        flat.add(
          PdfLabelBoxEntry(
            idCaja: e.idCaja,
            nombre: e.nombre,
            ubicacion: e.ubicacion,
            copies: 1,
            qrUri: e.qrUri,
          ),
        );
      }
    }
    return flat;
  }

  static Future<Uint8List> generatePdfBytes(PdfLabelsJob job) async {
    final flatLabels = expandEntries(job.entries);
    if (flatLabels.isEmpty) {
      throw ArgumentError(
        'Seleccioná al menos una caja para generar el archivo PDF.',
      );
    }

    final (fontRegular, fontBold, fontMono) = await _loadFonts();
    final doc = pw.Document(
      title: 'BoxHome — Etiquetas de Cajas',
      author: 'BoxHome',
      creator: 'BoxHome Flutter PDF Engine',
    );

    final theme = pw.ThemeData.withFont(
      base: fontRegular,
      bold: fontBold,
      fontFallback: [fontMono],
    );

    if (job.paper == 'thermal57') {
      // Mini impresora térmica portátil 57 mm: 1 etiqueta de alto contraste por corte
      const thermalFormat = PdfPageFormat(
        57 * PdfPageFormat.mm,
        76 * PdfPageFormat.mm,
        marginAll: 3 * PdfPageFormat.mm,
      );
      for (final label in flatLabels) {
        doc.addPage(
          pw.Page(
            pageFormat: thermalFormat,
            theme: theme,
            build: (_) => _buildThermal57Label(
              label,
              includeLocation: job.includeLocation,
              fontBold: fontBold,
              fontRegular: fontRegular,
              fontMono: fontMono,
            ),
          ),
        );
      }
      return doc.save();
    }

    final baseFormat = job.paper == 'letter'
        ? PdfPageFormat.letter
        : PdfPageFormat.a4;
    final pageFormat = baseFormat.copyWith(
      marginLeft: 10 * PdfPageFormat.mm,
      marginRight: 10 * PdfPageFormat.mm,
      marginTop: 10 * PdfPageFormat.mm,
      marginBottom: 10 * PdfPageFormat.mm,
    );

    final (cols, rowsPerSheet, tplTitle) = switch (job.template) {
      '3x7' => (3, 7, 'Grilla 3 × 7'),
      '1x1' => (1, 4, 'Etiqueta Grande Individual'),
      _ => (2, 4, 'Grilla 2 × 4'),
    };
    final perPage = cols * rowsPerSheet;
    final totalPages = (flatLabels.length / perPage).ceil();
    final paperTitle = job.paper == 'letter'
        ? 'Carta (215.9 × 279.4 mm)'
        : 'A4 (210 × 297 mm)';

    for (var pageIdx = 0; pageIdx < totalPages; pageIdx++) {
      final start = pageIdx * perPage;
      final end = (start + perPage).clamp(0, flatLabels.length);
      final slice = flatLabels.sublist(start, end);

      doc.addPage(
        pw.Page(
          pageFormat: pageFormat,
          theme: theme,
          build: (_) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Container(
                padding: const pw.EdgeInsets.only(bottom: 5),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(
                    bottom: pw.BorderSide(color: _slate200, width: 0.8),
                  ),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'BoxHome · Etiquetas',
                      style: pw.TextStyle(
                        font: fontBold,
                        fontSize: 8.5,
                        color: _slate600,
                      ),
                    ),
                    pw.Text(
                      '$paperTitle · $tplTitle · Pág. ${pageIdx + 1}/$totalPages',
                      style: pw.TextStyle(
                        font: fontRegular,
                        fontSize: 8.5,
                        color: _slate500,
                      ),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 8),
              _buildGridSheetBody(
                slice,
                cols: cols,
                template: job.template,
                includeLocation: job.includeLocation,
                fontBold: fontBold,
                fontRegular: fontRegular,
                fontMono: fontMono,
              ),
            ],
          ),
        ),
      );
    }

    return doc.save();
  }

  static pw.Widget _buildGridSheetBody(
    List<PdfLabelBoxEntry> slice, {
    required int cols,
    required String template,
    required bool includeLocation,
    required pw.Font fontBold,
    required pw.Font fontRegular,
    required pw.Font fontMono,
  }) {
    final gap = switch (template) {
      '3x7' => 2.4 * PdfPageFormat.mm,
      '1x1' => 4.2 * PdfPageFormat.mm,
      _ => 3.5 * PdfPageFormat.mm,
    };
    final actualRows = (slice.length / cols).ceil();

    final rowWidgets = <pw.Widget>[];
    for (var r = 0; r < actualRows; r++) {
      final cells = <pw.Widget>[];
      for (var c = 0; c < cols; c++) {
        final idx = r * cols + c;
        if (c > 0) cells.add(pw.SizedBox(width: gap));
        cells.add(
          pw.Expanded(
            child: idx < slice.length
                ? _buildSheetLabelCard(
                    slice[idx],
                    template: template,
                    includeLocation: includeLocation,
                    fontBold: fontBold,
                    fontRegular: fontRegular,
                    fontMono: fontMono,
                  )
                : pw.SizedBox(),
          ),
        );
      }
      if (r > 0) rowWidgets.add(pw.SizedBox(height: gap));
      rowWidgets.add(
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: cells,
        ),
      );
    }

    return pw.Column(
      mainAxisSize: pw.MainAxisSize.min,
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: rowWidgets,
    );
  }

  static pw.Widget _buildSheetLabelCard(
    PdfLabelBoxEntry item, {
    required String template,
    required bool includeLocation,
    required pw.Font fontBold,
    required pw.Font fontRegular,
    required pw.Font fontMono,
  }) {
    final isLarge = template == '1x1';
    final isCompact = template == '3x7';
    final qrSize = isLarge
        ? 45 * PdfPageFormat.mm
        : (isCompact ? 15.5 * PdfPageFormat.mm : 22 * PdfPageFormat.mm);
    final hasLoc =
        includeLocation && (item.ubicacion ?? '').trim().isNotEmpty;

    return pw.Container(
      padding: pw.EdgeInsets.all(
        isLarge
            ? 6.5 * PdfPageFormat.mm
            : (isCompact ? 2.3 * PdfPageFormat.mm : 3.2 * PdfPageFormat.mm),
      ),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(isLarge ? 9 : 7),
        border: pw.Border.all(
          color: _slate400,
          width: isLarge ? 1.5 : 1.0,
          style: pw.BorderStyle.dashed,
        ),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          _buildVectorQr(item.qrData, qrSize),
          pw.SizedBox(
            width: isLarge
                ? 7.5 * PdfPageFormat.mm
                : (isCompact ? 2.3 * PdfPageFormat.mm : 3.2 * PdfPageFormat.mm),
          ),
          pw.Expanded(
            child: pw.Column(
              mainAxisSize: pw.MainAxisSize.min,
              mainAxisAlignment: pw.MainAxisAlignment.center,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(
                  padding: pw.EdgeInsets.symmetric(
                    horizontal: isLarge ? 11 : (isCompact ? 4.5 : 5.5),
                    vertical: isLarge ? 3 : 1.2,
                  ),
                  decoration: pw.BoxDecoration(
                    color: _amber100,
                    borderRadius: pw.BorderRadius.circular(4.5),
                    border: pw.Border.all(
                      color: _amber500,
                      width: isLarge ? 1.0 : 0.75,
                    ),
                  ),
                  child: pw.Text(
                    '#${item.idCaja}',
                    style: pw.TextStyle(
                      font: fontMono,
                      fontSize: isLarge ? 20 : (isCompact ? 8.5 : 10.5),
                      color: _amber700,
                    ),
                  ),
                ),
                pw.SizedBox(height: isLarge ? 8 : (isCompact ? 2.5 : 3.5)),
                pw.Text(
                  item.nombre,
                  maxLines: isLarge ? 3 : 2,
                  overflow: pw.TextOverflow.clip,
                  style: pw.TextStyle(
                    font: fontBold,
                    fontSize: isLarge ? 23 : (isCompact ? 9.2 : 12),
                    color: _slate900,
                  ),
                ),
                if (hasLoc) ...[
                  pw.SizedBox(height: isLarge ? 5 : 2),
                  pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      _buildPinIcon(
                        sizePt: isLarge ? 13 : (isCompact ? 7.5 : 9),
                      ),
                      pw.SizedBox(width: isLarge ? 4 : 2.5),
                      pw.Expanded(
                        child: pw.Text(
                          item.ubicacion!.trim(),
                          maxLines: 1,
                          overflow: pw.TextOverflow.clip,
                          style: pw.TextStyle(
                            font: fontRegular,
                            fontSize: isLarge ? 13.5 : (isCompact ? 7.5 : 9.2),
                            color: _slate600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                pw.SizedBox(height: isLarge ? 4 : 2),
                pw.Text(
                  item.deepLinkUri,
                  maxLines: 1,
                  overflow: pw.TextOverflow.clip,
                  style: pw.TextStyle(
                    font: fontMono,
                    fontSize: isLarge ? 9.5 : (isCompact ? 6.5 : 8.2),
                    color: _slate500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildThermal57Label(
    PdfLabelBoxEntry item, {
    required bool includeLocation,
    required pw.Font fontBold,
    required pw.Font fontRegular,
    required pw.Font fontMono,
  }) {
    final hasLoc =
        includeLocation && (item.ubicacion ?? '').trim().isNotEmpty;
    return pw.Container(
      padding: const pw.EdgeInsets.all(6),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(5),
        border: pw.Border.all(
          color: PdfColors.black,
          width: 1.0,
          style: pw.BorderStyle.dashed,
        ),
      ),
      child: pw.Column(
        mainAxisAlignment: pw.MainAxisAlignment.center,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          _buildVectorQr(
            item.qrData,
            29 * PdfPageFormat.mm,
            darkColor: PdfColors.black,
          ),
          pw.SizedBox(height: 5),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: pw.BoxDecoration(
              color: PdfColors.black,
              borderRadius: pw.BorderRadius.circular(4),
            ),
            child: pw.Text(
              '#${item.idCaja}',
              style: pw.TextStyle(
                font: fontMono,
                fontSize: 12.5,
                color: PdfColors.white,
              ),
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            item.nombre,
            textAlign: pw.TextAlign.center,
            maxLines: 2,
            overflow: pw.TextOverflow.clip,
            style: pw.TextStyle(
              font: fontBold,
              fontSize: 10.5,
              color: PdfColors.black,
            ),
          ),
          if (hasLoc) ...[
            pw.SizedBox(height: 2.5),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.center,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                _buildPinIcon(
                  sizePt: 8,
                  headColor: PdfColors.black,
                  needleColor: PdfColors.black,
                  highlightColor: PdfColors.white,
                ),
                pw.SizedBox(width: 2.5),
                pw.Flexible(
                  child: pw.Text(
                    item.ubicacion!.trim(),
                    textAlign: pw.TextAlign.center,
                    maxLines: 1,
                    overflow: pw.TextOverflow.clip,
                    style: pw.TextStyle(
                      font: fontRegular,
                      fontSize: 8,
                      color: PdfColors.black,
                    ),
                  ),
                ),
              ],
            ),
          ],
          pw.SizedBox(height: 2.5),
          pw.Text(
            item.deepLinkUri,
            textAlign: pw.TextAlign.center,
            maxLines: 1,
            overflow: pw.TextOverflow.clip,
            style: pw.TextStyle(
              font: fontMono,
              fontSize: 7.2,
              color: PdfColors.black,
            ),
          ),
        ],
      ),
    );
  }

  /// Dibuja un ícono vectorial de chincheta/pin de ubicación (`📍`) nítido en PDF
  /// sin depender de fuentes de emoji instaladas en el visor o impresora.
  static pw.Widget _buildPinIcon({
    required double sizePt,
    PdfColor headColor = _red500,
    PdfColor needleColor = _slate500,
    PdfColor highlightColor = PdfColors.white,
  }) {
    return pw.SizedBox(
      width: sizePt,
      height: sizePt,
      child: pw.CustomPaint(
        size: PdfPoint(sizePt, sizePt),
        painter: (PdfGraphics canvas, PdfPoint size) {
          final s = size.x;
          final cx = s * 0.5;

          // Aguja metálica vertical hacia abajo
          canvas
            ..setStrokeColor(needleColor)
            ..setLineWidth(s * 0.11)
            ..moveTo(cx, s * 0.08)
            ..lineTo(cx, s * 0.56)
            ..strokePath();

          // Cabeza redonda roja del pin
          canvas
            ..setFillColor(headColor)
            ..drawEllipse(cx, s * 0.72, s * 0.25, s * 0.25)
            ..fillPath();

          // Brillo sutil superior izquierdo
          canvas
            ..setFillColor(highlightColor)
            ..drawEllipse(cx - s * 0.08, s * 0.79, s * 0.06, s * 0.06)
            ..fillPath();
        },
      ),
    );
  }

  /// Dibuja la matriz QR directamente como vectores nítidos en `PdfGraphics`,
  /// invirtiendo el eje Y (en PDF `(0,0)` es la esquina inferior izquierda).
  static pw.Widget _buildVectorQr(
    String data,
    double sizePt, {
    int marginModules = 1,
    PdfColor darkColor = _slate900,
  }) {
    final matrix = BoxHomeQr.encode(data);
    final total = matrix.size + (marginModules * 2);

    return pw.SizedBox(
      width: sizePt,
      height: sizePt,
      child: pw.CustomPaint(
        size: PdfPoint(sizePt, sizePt),
        painter: (PdfGraphics canvas, PdfPoint size) {
          canvas
            ..setFillColor(PdfColors.white)
            ..drawRect(0, 0, size.x, size.y)
            ..fillPath();

          final cell = size.x / total;
          canvas.setFillColor(darkColor);
          for (var r = 0; r < matrix.size; r++) {
            for (var c = 0; c < matrix.size; c++) {
              if (matrix.isDark(r, c)) {
                final x = (c + marginModules) * cell;
                final y = size.y - ((r + marginModules + 1) * cell);
                canvas.drawRect(x, y, cell + 0.08, cell + 0.08);
              }
            }
          }
          canvas.fillPath();
        },
      ),
    );
  }
}
