import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/pdf/pdf_labels_generator.dart';
import '../../core/qr/boxhome_qr.dart';
import '../../core/qr/qr_image_decoder.dart';
import '../../core/theme/boxhome_tokens.dart';
import '../../data/local/boxhome_database.dart';
import '../../data/models/inventory_models.dart';
import '../../state/boxhome_controller.dart';
import '../modals/inventory_modals.dart';
import '../widgets/boxhome_primitives.dart';
import '../widgets/browser_ux_widgets.dart';

/// Vista de Escáner QR y Acceso Manual (`viewQrScanner` en `prototipo/js/app.js`).
class QrScannerView extends StatefulWidget {
  const QrScannerView({
    super.key,
    required this.controller,
    required this.isMobile,
  });

  final BoxHomeController controller;
  final bool isMobile;

  @override
  State<QrScannerView> createState() => _QrScannerViewState();
}

class _QrScannerViewState extends State<QrScannerView> {
  final TextEditingController _manualCtrl = TextEditingController();
  final FocusNode _manualFocusNode = FocusNode();
  int _lastFocusSignal = 0;
  MobileScannerController? _scannerController;
  bool _cameraActive = false;
  bool _handlingDetection = false;
  bool _torchOn = false;

  bool get _supportsLiveCamera =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;

  @override
  void initState() {
    super.initState();
    _lastFocusSignal = widget.controller.focusPageFilterSignal;
  }

  @override
  void didUpdateWidget(covariant QrScannerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller.focusPageFilterSignal != _lastFocusSignal) {
      _lastFocusSignal = widget.controller.focusPageFilterSignal;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _manualFocusNode.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _manualCtrl.dispose();
    _manualFocusNode.dispose();
    _scannerController?.dispose();
    super.dispose();
  }

  void _startCamera() {
    if (!_supportsLiveCamera) {
      widget.controller.showToast(
        'En escritorio Linux/Windows usá "Escanear imagen QR" o el acceso manual #ID.',
      );
      return;
    }
    _scannerController?.dispose();
    _scannerController = MobileScannerController(
      formats: const [BarcodeFormat.qrCode],
    );
    setState(() {
      _cameraActive = true;
      _handlingDetection = false;
      _torchOn = false;
    });
  }

  void _stopCamera() {
    _scannerController?.dispose();
    _scannerController = null;
    if (mounted) {
      setState(() {
        _cameraActive = false;
        _torchOn = false;
      });
    }
  }

  Future<void> _toggleTorch() async {
    final ctrl = _scannerController;
    if (ctrl == null) return;
    try {
      await ctrl.toggleTorch();
      if (mounted) {
        setState(() => _torchOn = !_torchOn);
      }
    } catch (_) {
      widget.controller.showToast(
        'Este dispositivo no dispone de linterna controlable.',
        isError: true,
      );
    }
  }

  Future<void> _onBarcodeDetect(BarcodeCapture capture) async {
    if (_handlingDetection) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue?.trim();
      if (raw != null && raw.isNotEmpty) {
        _handlingDetection = true;
        _stopCamera();
        await widget.controller.handleManualOrQrInput(raw);
        return;
      }
    }
  }

  Future<void> _scanFromImageFile() async {
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: 'Seleccionar imagen con código QR',
        type: FileType.image,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final decoded = QrImageDecoder.decodeFromImageBytes(bytes);
      if (decoded.trim().isEmpty) {
        widget.controller.showToast(
          'No se detectó ningún código QR válido en la imagen seleccionada.',
          isError: true,
        );
        return;
      }
      await widget.controller.handleManualOrQrInput(decoded);
    } on QrDecodeException catch (e) {
      widget.controller.showToast(e.message, isError: true);
    } catch (e) {
      widget.controller.showToast(
        'Error al leer la imagen QR: $e',
        isError: true,
      );
    }
  }

  void _submit() {
    final text = _manualCtrl.text.trim();
    if (text.isEmpty) return;
    widget.controller.handleManualOrQrInput(text);
  }

  @override
  Widget build(BuildContext context) {
    final viewfinder = Container(
      constraints: const BoxConstraints(minHeight: 310),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [BoxHomeTokens.slate900, BoxHomeTokens.slate800],
        ),
        borderRadius: BorderRadius.circular(BoxHomeTokens.radiusLg),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (_cameraActive && _scannerController != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: SizedBox(
                height: 240,
                width: double.infinity,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    MobileScanner(
                      controller: _scannerController,
                      onDetect: _onBarcodeDetect,
                      errorBuilder: (ctx, err) => Container(
                        color: BoxHomeTokens.slate900,
                        padding: const EdgeInsets.all(16),
                        alignment: Alignment.center,
                        child: Text(
                          'No se pudo acceder a la cámara (${err.errorCode.name}). Usá "Escanear imagen QR" o el ingreso manual.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ),
                    IgnorePointer(
                      child: Container(
                        width: 170,
                        height: 170,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: const Color(0xCCFBBF24),
                            width: 2.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Container(
              width: 170,
              height: 170,
              decoration: BoxDecoration(
                color: const Color(0x0AFFFFFF),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: const Color(0xB3FBBF24),
                  width: 2,
                ),
              ),
              alignment: Alignment.center,
              child: const BoxHomeQrView(
                data: 'boxhome://caja/14',
                size: 120,
                foregroundColor: Colors.white,
                backgroundColor: BoxHomeTokens.slate900,
              ),
            ),
          const SizedBox(height: 14),
          Text(
            _cameraActive ? 'Cámara activa · Apuntá al QR' : 'Lector de Código QR',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _supportsLiveCamera
                ? 'Escaneá la etiqueta de una caja o un QR de invitación familiar con la cámara o desde una imagen.'
                : 'Cargá una foto/captura de una etiqueta QR o de una invitación familiar, o abrí la caja por #ID.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: BoxHomeTokens.slate300, fontSize: 12.5),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              if (_cameraActive) ...[
                BoxHomeButton(
                  label: _torchOn ? 'Apagar linterna' : 'Linterna',
                  small: true,
                  leadingIcon: _torchOn
                      ? Icons.flash_off_rounded
                      : Icons.flash_on_rounded,
                  variant: BoxHomeButtonVariant.dark,
                  onPressed: _toggleTorch,
                ),
                BoxHomeButton(
                  label: 'Detener cámara',
                  small: true,
                  leadingIcon: Icons.stop_circle_outlined,
                  variant: BoxHomeButtonVariant.primary,
                  onPressed: _stopCamera,
                ),
              ] else ...[
                if (_supportsLiveCamera)
                  BoxHomeButton(
                    label: 'Activar cámara QR',
                    small: true,
                    leadingIcon: Icons.videocam_outlined,
                    variant: BoxHomeButtonVariant.primary,
                    onPressed: _startCamera,
                  ),
                BoxHomeButton(
                  label: 'Escanear imagen QR',
                  small: true,
                  leadingIcon: Icons.image_search_rounded,
                  variant: _supportsLiveCamera
                      ? BoxHomeButtonVariant.dark
                      : BoxHomeButtonVariant.primary,
                  onPressed: _scanFromImageFile,
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              BoxHomeButton(
                label: 'Probar enlace Caja #14',
                small: true,
                variant: BoxHomeButtonVariant.dark,
                onPressed: () =>
                    widget.controller.handleDeepLinkUri('boxhome://caja/14'),
              ),
              BoxHomeButton(
                label: 'Probar enlace Caja #9 (Papelera)',
                small: true,
                variant: BoxHomeButtonVariant.dark,
                onPressed: () =>
                    widget.controller.handleDeepLinkUri('boxhome://caja/9'),
              ),
            ],
          ),
        ],
      ),
    );

    final manualCard = BoxHomeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Acceso manual por número o nombre',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          const Text(
            'Si la etiqueta está gastada o estás desde la computadora sin cámara, escribí el número de caja (ej. #14), su nombre o un enlace boxhome://.',
            style: TextStyle(fontSize: 12.5, color: BoxHomeTokens.slate500),
          ),
          const SizedBox(height: 14),
          const Text(
            'Número #ID, nombre o enlace',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: BoxHomeTokens.slate700,
            ),
          ),
          const SizedBox(height: 5),
          TextField(
            controller: _manualCtrl,
            focusNode: _manualFocusNode,
            onSubmitted: (_) => _submit(),
            decoration: const InputDecoration(
              hintText: 'Ej: 14, #14 o Cosas de Navidad',
            ),
          ),
          const SizedBox(height: 12),
          BoxHomeButton(
            label: 'Abrir directamente →',
            variant: BoxHomeButtonVariant.dark,
            expandWidth: true,
            onPressed: _submit,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Divider(height: 1, color: BoxHomeTokens.slate200),
          ),
          const Text(
            'Enlaces directos compatibles:',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: BoxHomeTokens.slate600,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'boxhome://caja/<numero>\nboxhome://conectar?folder=<carpeta>',
            style: TextStyle(
              fontFamily: BoxHomeTokens.fontMono,
              fontSize: 12,
              color: BoxHomeTokens.slate500,
              height: 1.5,
            ),
          ),
        ],
      ),
    );

    if (widget.isMobile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          viewfinder,
          const SizedBox(height: 16),
          manualCard,
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 11, child: viewfinder),
        const SizedBox(width: 16),
        Expanded(flex: 10, child: manualCard),
      ],
    );
  }
}

/// Vista de Etiquetas PDF (`viewPdfLabels` en `prototipo/js/app.js`).
class PdfLabelsView extends StatefulWidget {
  const PdfLabelsView({
    super.key,
    required this.controller,
    required this.isMobile,
  });

  final BoxHomeController controller;
  final bool isMobile;

  @override
  State<PdfLabelsView> createState() => _PdfLabelsViewState();
}

class _PdfLabelsViewState extends State<PdfLabelsView> {
  late final TextEditingController _filterCtrl;
  final FocusNode _filterFocusNode = FocusNode();
  int _lastFocusSignal = 0;

  BoxHomeController get controller => widget.controller;
  bool get isMobile => widget.isMobile;

  @override
  void initState() {
    super.initState();
    _filterCtrl = TextEditingController(text: controller.pdfFilterQuery);
    _lastFocusSignal = controller.focusPageFilterSignal;
  }

  @override
  void didUpdateWidget(covariant PdfLabelsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_filterCtrl.text != controller.pdfFilterQuery) {
      _filterCtrl.value = TextEditingValue(
        text: controller.pdfFilterQuery,
        selection: TextSelection.collapsed(
          offset: controller.pdfFilterQuery.length,
        ),
      );
    }
    if (controller.focusPageFilterSignal != _lastFocusSignal) {
      _lastFocusSignal = controller.focusPageFilterSignal;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _filterFocusNode.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _filterCtrl.dispose();
    _filterFocusNode.dispose();
    super.dispose();
  }

  String _defaultPdfFileName() {
    if (controller.pdfPaper == 'thermal57') {
      return 'boxhome-etiquetas-termica-57mm.pdf';
    }
    return 'boxhome-etiquetas-${controller.pdfPaper}-${controller.pdfTemplate}.pdf';
  }

  PdfLabelsJob _buildPdfJob(List<CajaRecord> selectedBoxes) {
    return PdfLabelsJob(
      paper: controller.pdfPaper,
      template: controller.pdfTemplate,
      includeLocation: controller.pdfIncludeLocation,
      entries: [
        for (final b in selectedBoxes)
          PdfLabelBoxEntry(
            idCaja: b.idCaja,
            nombre: b.nombre,
            ubicacion: controller.db?.getAlmacenById(b.idAlmacen)?.ubicacion,
            copies: controller.getPdfCopies(b.idCaja),
          ),
      ],
    );
  }

  Future<void> _exportPdfFile(
    List<CajaRecord> selectedBoxes,
    int totalLabels,
  ) async {
    try {
      final bytes = await PdfLabelsGenerator.generatePdfBytes(
        _buildPdfJob(selectedBoxes),
      );
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Guardar etiquetas PDF de BoxHome',
        fileName: _defaultPdfFileName(),
        bytes: bytes,
        mimeType: 'application/pdf',
      );
      if (saved != null) {
        controller.showToast(
          'PDF guardado correctamente ($totalLabels etiqueta(s)).',
        );
      }
    } catch (e) {
      controller.showToast('Error al exportar PDF: $e', isError: true);
    }
  }

  Future<void> _openPdfForPrinting(
    List<CajaRecord> selectedBoxes,
    int totalLabels,
  ) async {
    try {
      final bytes = await PdfLabelsGenerator.generatePdfBytes(
        _buildPdfJob(selectedBoxes),
      );
      final tempDir = await getTemporaryDirectory();
      final outFile = File(p.join(tempDir.path, _defaultPdfFileName()));
      await outFile.writeAsBytes(bytes, flush: true);
      final opened = await launchUrl(
        Uri.file(outFile.path),
        mode: LaunchMode.externalApplication,
      );
      controller.showToast(
        opened
            ? 'PDF abierto para imprimir ($totalLabels etiqueta(s)).'
            : 'PDF generado en ${outFile.path}',
      );
    } catch (e) {
      controller.showToast('Error al preparar impresión PDF: $e', isError: true);
    }
  }

  List<CajaRecord> _filteredBoxes() {
    final all = controller.activeCajas;
    final almFilter = controller.pdfFilterAlmacen;
    final q = stripDiacritics(controller.pdfFilterQuery);
    final qNum = q.replaceFirst('#', '');

    return all.where((b) {
      if (almFilter != null && b.idAlmacen != almFilter) return false;
      if (q.isEmpty) return true;
      final alm = controller.db?.getAlmacenById(b.idAlmacen);
      return stripDiacritics(b.nombre).contains(q) ||
          (alm != null && stripDiacritics(alm.ubicacion).contains(q)) ||
          '#${b.idCaja}'.contains(q) ||
          (qNum.isNotEmpty && '${b.idCaja}'.contains(qNum));
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final stacked = isMobile || screenW <= 1220;
    final visibleBoxes = _filteredBoxes();
    final hasFilter =
        controller.pdfFilterAlmacen != null ||
        controller.pdfFilterQuery.trim().isNotEmpty;
    final isThermal = controller.pdfPaper == 'thermal57';

    final selectedBoxes = controller.pdfSelectedBoxIds
        .map((id) => controller.db?.getCajaById(id))
        .whereType<CajaRecord>()
        .where((b) => b.isActive)
        .toList(growable: false);
    final totalLabels = selectedBoxes.fold<int>(
      0,
      (acc, b) => acc + controller.getPdfCopies(b.idCaja),
    );

    final summaryText = selectedBoxes.isEmpty
        ? 'Ninguna caja seleccionada'
        : '${selectedBoxes.length} ${selectedBoxes.length == 1 ? 'caja' : 'cajas'} · '
              '$totalLabels ${totalLabels == 1 ? 'etiqueta a imprimir' : 'etiquetas a imprimir'}'
              '${hasFilter ? ' · ${visibleBoxes.length} visible(s)' : ''}';

    final controlsCard = BoxHomeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Configuración PDF',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 14),
          const Text(
            'Tamaño de hoja / rollo',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: BoxHomeTokens.slate700,
            ),
          ),
          const SizedBox(height: 5),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: controller.pdfPaper,
            items: const [
              DropdownMenuItem(
                value: 'a4',
                child: Text(
                  'A4 (210 × 297 mm)',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              DropdownMenuItem(
                value: 'letter',
                child: Text(
                  'Carta / Letter (215.9 × 279.4 mm)',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              DropdownMenuItem(
                value: 'thermal57',
                child: Text(
                  'Mini impresora térmica portátil (57 mm)',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            onChanged: (val) {
              if (val != null) controller.setPdfPaper(val);
            },
          ),
          const SizedBox(height: 14),
          if (isThermal)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
              decoration: BoxDecoration(
                color: BoxHomeTokens.slate100,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'Rollo térmico portátil de 57 mm (compatible con rollos estándar 57/58 mm): imprime etiquetas continuas según la cantidad elegida por caja.',
                style: TextStyle(fontSize: 12.5, color: BoxHomeTokens.slate600),
              ),
            )
          else ...[
            const Text(
              'Distribución en hoja',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: BoxHomeTokens.slate700,
              ),
            ),
            const SizedBox(height: 5),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: controller.pdfTemplate,
              items: const [
                DropdownMenuItem(
                  value: '2x4',
                  child: Text(
                    'Grilla 2 × 4 (8 por hoja)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                DropdownMenuItem(
                  value: '3x7',
                  child: Text(
                    'Grilla 3 × 7 (21 por hoja)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                DropdownMenuItem(
                  value: '1x1',
                  child: Text(
                    'Etiqueta Grande Individual',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              onChanged: (val) {
                if (val != null) controller.setPdfTemplate(val);
              },
            ),
          ],
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(9),
            onTap: () =>
                controller.setPdfIncludeLocation(!controller.pdfIncludeLocation),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Checkbox(
                    value: controller.pdfIncludeLocation,
                    visualDensity: VisualDensity.compact,
                    onChanged: (v) =>
                        controller.setPdfIncludeLocation(v ?? true),
                  ),
                  const SizedBox(width: 4),
                  const Expanded(
                    child: Text(
                      'Incluir ubicación del almacén en cada etiqueta',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: BoxHomeTokens.slate700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Cajas y cantidad',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  BoxHomeButton(
                    label: 'Todas',
                    small: true,
                    onPressed: () =>
                        controller.selectAllFilteredPdfBoxes(visibleBoxes),
                  ),
                  const SizedBox(width: 6),
                  BoxHomeButton(
                    label: 'Ninguna',
                    small: true,
                    onPressed: () => controller.clearFilteredPdfBoxes(
                      visibleBoxes,
                      hasFilter,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<int?>(
            isExpanded: true,
            initialValue: controller.pdfFilterAlmacen,
            items: [
              const DropdownMenuItem(
                value: null,
                child: Text(
                  'Todos los almacenes',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              for (final a in controller.activeAlmacenes)
                DropdownMenuItem(
                  value: a.idAlmacen,
                  child: Text(
                    a.ubicacion,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: controller.setPdfFilterAlmacen,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _filterCtrl,
            focusNode: _filterFocusNode,
            onChanged: controller.setPdfFilterQuery,
            decoration: const InputDecoration(
              hintText: 'Buscar por #ID o nombre...',
            ),
          ),
          const SizedBox(height: 8),
          Container(
            constraints: BoxConstraints(maxHeight: isMobile ? 260 : 340),
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: BoxHomeTokens.slate50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: BoxHomeTokens.slate200),
            ),
            child: visibleBoxes.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: Text(
                      'No hay cajas que coincidan con ese filtro.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: BoxHomeTokens.slate500,
                      ),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: visibleBoxes.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (_, idx) {
                      final b = visibleBoxes[idx];
                      final checked = controller.pdfSelectedBoxIds.contains(
                        b.idCaja,
                      );
                      final copies = controller.getPdfCopies(b.idCaja);
                      final alm = controller.db?.getAlmacenById(b.idAlmacen);
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: checked
                              ? BoxHomeTokens.amber50
                              : BoxHomeTokens.surface,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: checked
                                ? BoxHomeTokens.amber600
                                : BoxHomeTokens.slate200,
                          ),
                        ),
                        child: Row(
                          children: [
                            Checkbox(
                              value: checked,
                              visualDensity: VisualDensity.compact,
                              onChanged: (v) => controller
                                  .togglePdfBoxSelection(b.idCaja, v ?? false),
                            ),
                            BoxHomePill(
                              text: '#${b.idCaja}',
                              tone: BoxHomePillTone.id,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    b.nombre,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (alm != null)
                                    Text(
                                      alm.ubicacion,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: BoxHomeTokens.slate500,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (checked)
                              Container(
                                decoration: BoxDecoration(
                                  color: BoxHomeTokens.surface,
                                  borderRadius: BorderRadius.circular(7),
                                  border: Border.all(
                                    color: BoxHomeTokens.slate300,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    InkWell(
                                      onTap: copies <= 1
                                          ? null
                                          : () => controller.setPdfBoxCopies(
                                              b.idCaja,
                                              copies - 1,
                                            ),
                                      child: const SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: Center(
                                          child: Text(
                                            '−',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                      ),
                                      child: Text(
                                        '$copies',
                                        style: const TextStyle(
                                          fontFamily: BoxHomeTokens.fontMono,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    InkWell(
                                      onTap: copies >= 50
                                          ? null
                                          : () => controller.setPdfBoxCopies(
                                              b.idCaja,
                                              copies + 1,
                                            ),
                                      child: const SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: Center(
                                          child: Text(
                                            '+',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 8),
          Text(
            summaryText,
            style: const TextStyle(fontSize: 12.5, color: BoxHomeTokens.slate500),
          ),
          const SizedBox(height: 14),
          BoxHomeButton(
            label: 'Guardar / Exportar PDF',
            variant: BoxHomeButtonVariant.primary,
            leadingIcon: Icons.download_rounded,
            expandWidth: true,
            onPressed: selectedBoxes.isEmpty
                ? null
                : () => _exportPdfFile(selectedBoxes, totalLabels),
          ),
          const SizedBox(height: 8),
          BoxHomeButton(
            label: 'Imprimir / Abrir en visor PDF',
            leadingIcon: Icons.print_outlined,
            expandWidth: true,
            onPressed: selectedBoxes.isEmpty
                ? null
                : () => _openPdfForPrinting(selectedBoxes, totalLabels),
          ),
        ],
      ),
    );

    final previewStage = _PdfPaperStage(
      controller: controller,
      selectedBoxes: selectedBoxes,
      totalLabels: totalLabels,
      isMobile: isMobile,
    );

    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          controlsCard,
          const SizedBox(height: 18),
          previewStage,
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 400, child: controlsCard),
        const SizedBox(width: 18),
        Expanded(child: previewStage),
      ],
    );
  }
}

class _PdfPaperStage extends StatelessWidget {
  const _PdfPaperStage({
    required this.controller,
    required this.selectedBoxes,
    required this.totalLabels,
    required this.isMobile,
  });

  final BoxHomeController controller;
  final List<CajaRecord> selectedBoxes;
  final int totalLabels;
  final bool isMobile;

  @override
  Widget build(BuildContext context) {
    final isThermal = controller.pdfPaper == 'thermal57';
    final paperName = switch (controller.pdfPaper) {
      'thermal57' => 'Térmica portátil 57 mm',
      'letter' => 'Carta (215.9 × 279.4 mm)',
      _ => 'A4 (210 × 297 mm)',
    };
    final tplName = isThermal
        ? '1 etiqueta por corte'
        : switch (controller.pdfTemplate) {
            '3x7' => 'Grilla 3 × 7',
            '1x1' => 'Etiqueta Grande Individual',
            _ => 'Grilla 2 × 4',
          };

    final expandedLabels = <CajaRecord>[];
    for (final b in selectedBoxes) {
      final copies = controller.getPdfCopies(b.idCaja);
      for (var i = 0; i < copies; i++) {
        expandedLabels.add(b);
      }
    }

    final cols = isThermal || isMobile || controller.pdfTemplate == '1x1'
        ? 1
        : (controller.pdfTemplate == '3x7' ? 3 : 2);

    return Container(
      padding: EdgeInsets.all(isMobile ? 10 : 16),
      decoration: BoxDecoration(
        color: BoxHomeTokens.slate200,
        borderRadius: BorderRadius.circular(BoxHomeTokens.radiusLg),
      ),
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: isThermal
              ? 248
              : (controller.pdfPaper == 'letter' ? 700 : 680),
          minHeight: isMobile ? 0 : (isThermal ? 320 : 560),
        ),
        child: Container(
          padding: EdgeInsets.all(isThermal ? 12 : (isMobile ? 12 : 20)),
          decoration: BoxDecoration(
            color: BoxHomeTokens.surface,
            borderRadius: BorderRadius.circular(isThermal ? 4 : 8),
            boxShadow: BoxHomeTokens.floatShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.only(bottom: 6),
                decoration: const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: BoxHomeTokens.slate200),
                  ),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  runSpacing: 2,
                  children: [
                    const Text(
                      'BoxHome · Etiquetas',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: BoxHomeTokens.slate600,
                      ),
                    ),
                    Text(
                      '$paperName · $tplName${totalLabels > 0 ? ' · $totalLabels etiqueta(s)' : ''}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: BoxHomeTokens.slate500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (expandedLabels.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(36),
                  child: Text(
                    'Seleccioná al menos una caja activa para generar la vista previa.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: BoxHomeTokens.slate500),
                  ),
                )
              else
                _buildLabelsGrid(expandedLabels, cols, isThermal),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLabelsGrid(
    List<CajaRecord> labels,
    int cols,
    bool isThermal,
  ) {
    final isLarge = !isThermal && controller.pdfTemplate == '1x1';
    final isCompact = !isThermal && controller.pdfTemplate == '3x7';

    Widget buildLabel(CajaRecord box) {
      final alm = controller.db?.getAlmacenById(box.idAlmacen);
      final uri = 'boxhome://caja/${box.idCaja}';
      final qrSize = isThermal
          ? 92.0
          : (isLarge ? 140.0 : (isCompact ? 50.0 : 68.0));

      return Container(
        padding: EdgeInsets.all(isLarge ? 20 : (isCompact ? 7 : 10)),
        decoration: BoxDecoration(
          color: BoxHomeTokens.surface,
          borderRadius: BorderRadius.circular(isThermal ? 6 : 10),
          border: Border.all(
            color: BoxHomeTokens.slate400,
            width: isLarge ? 1.8 : 1.2,
          ),
        ),
        child: isThermal
            ? Column(
                children: [
                  BoxHomeQrView(data: uri, size: qrSize, marginModules: 1),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: BoxHomeTokens.slate900,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '#${box.idCaja}',
                      style: const TextStyle(
                        fontFamily: BoxHomeTokens.fontMono,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    box.nombre,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  if (controller.pdfIncludeLocation && alm != null)
                    Text(
                      alm.ubicacion,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 11,
                        color: BoxHomeTokens.slate600,
                      ),
                    ),
                ],
              )
            : Row(
                children: [
                  BoxHomeQrView(data: uri, size: qrSize, marginModules: 1),
                  SizedBox(width: isLarge ? 20 : 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        BoxHomePill(
                          text: '#${box.idCaja}',
                          tone: BoxHomePillTone.id,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          box.nombre,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: isLarge
                                ? 22
                                : (isCompact ? 12 : 14.5),
                          ),
                        ),
                        if (controller.pdfIncludeLocation && alm != null)
                          Text(
                            alm.ubicacion,
                            style: TextStyle(
                              fontSize: isLarge ? 14 : 11.5,
                              color: BoxHomeTokens.slate600,
                            ),
                          ),
                        Text(
                          uri,
                          style: const TextStyle(
                            fontFamily: BoxHomeTokens.fontMono,
                            fontSize: 10,
                            color: BoxHomeTokens.slate400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      );
    }

    if (cols == 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            buildLabel(labels[i]),
          ],
        ],
      );
    }

    final rows = <Widget>[];
    for (var i = 0; i < labels.length; i += cols) {
      final slice = labels.sublist(i, (i + cols).clamp(0, labels.length));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var j = 0; j < cols; j++) ...[
                if (j > 0) SizedBox(width: isCompact ? 7 : 10),
                Expanded(
                  child: j < slice.length
                      ? buildLabel(slice[j])
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        for (var r = 0; r < rows.length; r++) ...[
          if (r > 0) SizedBox(height: isCompact ? 7 : 10),
          rows[r],
        ],
      ],
    );
  }
}

/// Vista de Archivados / Papelera (`viewTrash` en `prototipo/js/app.js`).
class TrashView extends StatelessWidget {
  const TrashView({super.key, required this.controller});

  final BoxHomeController controller;

  @override
  Widget build(BuildContext context) {
    final archived = controller.archivedEntities;
    final allRows = <_TrashItemRowData>[
      for (final a in archived.almacenes)
        _TrashItemRowData(
          kind: 'almacen',
          id: a.idAlmacen,
          title: 'Almacén #${a.idAlmacen} · ${a.ubicacion}',
          contextText: (a.descripcion ?? '').trim().isNotEmpty
              ? a.descripcion!
              : 'Espacio archivado',
          fechaBaja: a.fechaBaja,
          photoCount:
              controller.db?.countCascadePhotosForEntity(
                'almacen',
                a.idAlmacen,
              ) ??
              a.fotos.length,
        ),
      for (final c in archived.cajas)
        _TrashItemRowData(
          kind: 'caja',
          id: c.idCaja,
          title: 'Caja #${c.idCaja} · ${c.nombre}',
          contextText:
              'Almacén: ${controller.db?.getAlmacenById(c.idAlmacen)?.ubicacion ?? '—'}',
          fechaBaja: c.fechaBaja,
          photoCount:
              controller.db?.countCascadePhotosForEntity('caja', c.idCaja) ??
              c.fotos.length,
        ),
      for (final p in archived.productos)
        _TrashItemRowData(
          kind: 'producto',
          id: p.idProductoXCaja,
          title: p.mostrarCantidad
              ? '${p.nombre} (${p.cantidad} unid.)'
              : p.nombre,
          contextText: () {
            final box = controller.db?.getCajaById(p.idCaja);
            return box != null
                ? 'Dentro de Caja #${box.idCaja} · ${box.nombre}'
                : 'Caja eliminada';
          }(),
          fechaBaja: p.fechaBaja,
          photoCount: p.fotos.length,
        ),
      for (final cat in archived.catalogo)
        _TrashItemRowData(
          kind: 'catalogo',
          id: cat.idCatalogo,
          title: cat.nombre,
          contextText: (cat.descripcion ?? '').trim().isNotEmpty
              ? cat.descripcion!
              : 'Artículo del catálogo reutilizable',
          fechaBaja: cat.fechaBaja,
          photoCount: 0,
        ),
    ];

    final byCategory = controller.trashFilter == 'all'
        ? allRows
        : allRows
              .where((r) => r.kind == controller.trashFilter)
              .toList(growable: false);

    final findQ = stripDiacritics(controller.inlineFindQuery);
    final filtered = (controller.inlineFindOpen && findQ.isNotEmpty)
        ? byCategory
              .where(
                (r) =>
                    stripDiacritics(r.title).contains(findQ) ||
                    stripDiacritics(r.contextText).contains(findQ),
              )
              .toList(growable: false)
        : byCategory;

    final totalFilteredPhotos = filtered.fold<int>(
      0,
      (acc, r) => acc + r.photoCount,
    );

    final chips = [
      ('all', 'Todos (${allRows.length})'),
      ('almacen', 'Almacenes (${archived.almacenes.length})'),
      ('caja', 'Cajas (${archived.cajas.length})'),
      ('producto', 'Productos (${archived.productos.length})'),
      ('catalogo', 'Catálogo (${archived.catalogo.length})'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (controller.inlineFindOpen)
          BrowserFindBar(
            controller: controller,
            matchCount: filtered.length,
            totalCount: byCategory.length,
            hintText: 'Filtrar elementos en la papelera...',
          ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                for (final chip in chips)
                  InkWell(
                    onTap: () => controller.setTrashFilter(chip.$1),
                    borderRadius: BorderRadius.circular(
                      BoxHomeTokens.radiusPill,
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: controller.trashFilter == chip.$1
                            ? BoxHomeTokens.slate900
                            : BoxHomeTokens.surface,
                        borderRadius: BorderRadius.circular(
                          BoxHomeTokens.radiusPill,
                        ),
                        border: Border.all(
                          color: controller.trashFilter == chip.$1
                              ? BoxHomeTokens.slate900
                              : BoxHomeTokens.slate200,
                        ),
                      ),
                      child: Text(
                        chip.$2,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: controller.trashFilter == chip.$1
                              ? Colors.white
                              : BoxHomeTokens.slate700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (filtered.isNotEmpty)
              BoxHomeButton(
                label: 'Eliminar todo (${filtered.length})',
                small: true,
                leadingIcon: Icons.delete_outline_rounded,
                variant: BoxHomeButtonVariant.dangerOutline,
                onPressed: () => showConfirmPurgeAllModal(
                  context,
                  controller,
                  filterKind: controller.trashFilter,
                  itemCount: filtered.length,
                  photoCount: totalFilteredPhotos,
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (filtered.isEmpty)
          const BoxHomeCard(
            child: Text(
              'La papelera está vacía en esta categoría.',
              style: TextStyle(color: BoxHomeTokens.slate500),
            ),
          )
        else
          Column(
            children: [
              for (final r in filtered)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 13,
                  ),
                  decoration: BoxDecoration(
                    color: BoxHomeTokens.surface,
                    borderRadius: BorderRadius.circular(BoxHomeTokens.radiusMd),
                    border: Border.all(color: BoxHomeTokens.slate200),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              BoxHomePill(
                                text: switch (r.kind) {
                                  'almacen' => 'Almacén',
                                  'caja' => 'Caja',
                                  'catalogo' => 'Catálogo',
                                  _ => 'Producto',
                                },
                                tone: switch (r.kind) {
                                  'almacen' => BoxHomePillTone.slate,
                                  'caja' => BoxHomePillTone.id,
                                  'catalogo' => BoxHomePillTone.emerald,
                                  _ => BoxHomePillTone.sky,
                                },
                              ),
                              Text(
                                r.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                              if (r.photoCount > 0)
                                BoxHomePill(
                                  text: 'Incluye ${r.photoCount} foto(s)',
                                  tone: BoxHomePillTone.danger,
                                  leadingIcon: Icons.image_outlined,
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${r.contextText} · Eliminado: ${formatShortDateIso(r.fechaBaja)}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: BoxHomeTokens.slate500,
                            ),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          BoxHomeButton(
                            label: 'Restaurar',
                            small: true,
                            variant: BoxHomeButtonVariant.emerald,
                            onPressed: () =>
                                controller.restoreEntity(r.kind, r.id),
                          ),
                          BoxHomeButton(
                            label: 'Eliminar definitivo',
                            small: true,
                            variant: BoxHomeButtonVariant.dangerOutline,
                            onPressed: () => showConfirmPurgeModal(
                              context,
                              controller,
                              kind: r.kind,
                              id: r.id,
                              title: r.title,
                              photoCount: r.photoCount,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _TrashItemRowData {
  const _TrashItemRowData({
    required this.kind,
    required this.id,
    required this.title,
    required this.contextText,
    required this.fechaBaja,
    required this.photoCount,
  });

  final String kind;
  final int id;
  final String title;
  final String contextText;
  final String? fechaBaja;
  final int photoCount;
}

/// Vista de Compartir y Ajustes (`viewSettings` en `prototipo/js/app.js`),
/// conectada con OAuth 2.0 (`drive.file`), Google Picker y `flutter_secure_storage`.
class SettingsAndShareView extends StatelessWidget {
  const SettingsAndShareView({
    super.key,
    required this.controller,
    required this.isMobile,
  });

  final BoxHomeController controller;
  final bool isMobile;

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final singleCol = isMobile || screenW <= 960;
    final shareUri = controller.shareInviteUri;
    final binding = controller.driveBinding;
    final session = controller.sessionTokens;

    final shareCard = BoxHomeCard(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Compartir inventario',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const BoxHomePill(
                    text: 'Sin crear cuentas',
                    tone: BoxHomePillTone.emerald,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'Escaneá este QR desde otro celular o compartí el enlace para que otra persona de la casa vea y actualice el mismo inventario.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: BoxHomeTokens.slate500),
              ),
              const SizedBox(height: 14),
              Container(
                width: 176,
                height: 176,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: BoxHomeTokens.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: BoxHomeTokens.slate200, width: 1.5),
                  boxShadow: BoxHomeTokens.cardShadow,
                ),
                alignment: Alignment.center,
                child: BoxHomeQrView(data: shareUri, size: 152),
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: BoxHomeTokens.slate100,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: BoxHomeTokens.slate200),
                ),
                child: Text(
                  shareUri,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: BoxHomeTokens.fontMono,
                    fontSize: 12,
                    color: BoxHomeTokens.slate700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BoxHomeButton(
                label: 'Copiar enlace de invitación',
                variant: BoxHomeButtonVariant.primary,
                expandWidth: true,
                leadingIcon: Icons.copy_rounded,
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: shareUri));
                  controller.showToast('Enlace de invitación copiado.');
                },
              ),
              const SizedBox(height: 8),
              BoxHomeButton(
                label: 'Guardar imagen QR (.png)',
                expandWidth: true,
                leadingIcon: Icons.download_rounded,
                onPressed: () async {
                  try {
                    final pngBytes = BoxHomeQr.renderPngBytes(
                      shareUri,
                      targetSizePx: 640,
                    );
                    final saved = await FilePicker.saveFile(
                      dialogTitle: 'Guardar código QR de invitación',
                      fileName: 'boxhome-invitacion-qr.png',
                      bytes: pngBytes,
                      mimeType: 'image/png',
                    );
                    if (saved != null) {
                      controller.showToast('Imagen QR de invitación guardada.');
                    }
                  } catch (e) {
                    controller.showToast(
                      'No se pudo guardar la imagen QR: $e',
                      isError: true,
                    );
                  }
                },
              ),
              if (binding != null) ...[
                const SizedBox(height: 8),
                BoxHomeButton(
                  label: 'Abrir carpeta en Google Drive ↗',
                  expandWidth: true,
                  leadingIcon: Icons.open_in_new_rounded,
                  onPressed: () {
                    launchUrl(
                      Uri.parse(
                        'https://drive.google.com/drive/folders/${binding.folderId}',
                      ),
                      mode: LaunchMode.externalApplication,
                    );
                  },
                ),
              ],
            ],
          ),
        ],
      ),
    );

    final driveStatusPill = !controller.isOnline
        ? const BoxHomePill(text: 'Sin red', tone: BoxHomePillTone.danger)
        : controller.isDriveFolderLinked
            ? const BoxHomePill(
                text: 'Conectada',
                tone: BoxHomePillTone.emerald,
              )
            : const BoxHomePill(
                text: 'SQLite local',
                tone: BoxHomePillTone.slate,
              );

    final driveCard = BoxHomeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Carpeta en Google Drive',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  driveStatusPill,
                ],
              ),
              const SizedBox(height: 14),
              _SettingsKvRow(
                label: 'Carpeta',
                value: binding?.folderName ?? 'Sin vincular todavía',
              ),
              const SizedBox(height: 10),
              _SettingsKvRow(
                label: 'Cuenta Google',
                value: session?.accountEmail ??
                    (controller.isSignedIn
                        ? 'Sesión activa (drive.file)'
                        : 'No autenticada'),
              ),
              const SizedBox(height: 10),
              _SettingsKvRow(
                label: 'Última actualización',
                value: formatShortDateIso(binding?.lastSyncAtIso),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!controller.isSignedIn)
                BoxHomeButton(
                  label: 'Iniciar sesión con Google Drive (drive.file)',
                  variant: BoxHomeButtonVariant.primary,
                  expandWidth: true,
                  onPressed: controller.signInWithGoogleDrive,
                )
              else ...[
                BoxHomeButton(
                  label: binding != null
                      ? 'Cambiar carpeta de Google Drive'
                      : 'Crear o vincular carpeta en Google Drive',
                  variant: binding != null
                      ? BoxHomeButtonVariant.outline
                      : BoxHomeButtonVariant.primary,
                  expandWidth: true,
                  onPressed: () => showDriveFolderSetupModal(context, controller),
                ),
                const SizedBox(height: 8),
                if (binding != null) ...[
                  BoxHomeButton(
                    label: 'Sincronizar ahora con Google Drive',
                    expandWidth: true,
                    onPressed: controller.refreshFromDrive,
                  ),
                  const SizedBox(height: 8),
                ],
              ],
              BoxHomeButton(
                label: 'Configurar credenciales OAuth / Picker',
                expandWidth: true,
                leadingIcon: Icons.vpn_key_outlined,
                onPressed: () => showOAuthCredentialsModal(context, controller),
              ),
              const SizedBox(height: 8),
              BoxHomeButton(
                label: 'Tutorial: Configurar OAuth Google Drive',
                expandWidth: true,
                leadingIcon: Icons.menu_book_outlined,
                onPressed: () => showOAuthTutorialModal(context),
              ),
              if (!controller.isDriveFolderLinked) ...[
                const SizedBox(height: 8),
                BoxHomeButton(
                  label: 'Cargar datos de demostración en SQLite',
                  expandWidth: true,
                  onPressed: controller.loadDemoDataIntoLocalSqlite,
                ),
              ],
              if (controller.isSignedIn) ...[
                const SizedBox(height: 8),
                BoxHomeButton(
                  label: 'Cerrar sesión y desvincular dispositivo',
                  variant: BoxHomeButtonVariant.dangerOutline,
                  expandWidth: true,
                  onPressed: controller.disconnectGoogleDrive,
                ),
              ],
            ],
          ),
        ],
      ),
    );

    final browserUxCard = BoxHomeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Navegación y Apariencia',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              BoxHomePill(
                text: 'Zoom ${controller.uiScalePercent}%',
                tone: BoxHomePillTone.id,
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Los atajos estilo navegador (Mouse 4/5, Alt+←/→, Ctrl+K, Ctrl+F, F5 y Ctrl + +/-/0) están siempre activos en ventana única.',
            style: TextStyle(fontSize: 12.5, color: BoxHomeTokens.slate500),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: BoxHomeTokens.slate50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: BoxHomeTokens.slate200),
            ),
            child: Row(
              children: [
                Checkbox(
                  value: controller.showBrowserToolbar,
                  visualDensity: VisualDensity.compact,
                  onChanged: (val) =>
                      controller.setShowBrowserToolbar(val ?? false),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: InkWell(
                    onTap: () => controller.setShowBrowserToolbar(
                      !controller.showBrowserToolbar,
                    ),
                    child: const Text(
                      'Mostrar controles discretos (← → ↻) en barra superior',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: BoxHomeTokens.slate800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: BoxHomeTokens.slate50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: BoxHomeTokens.slate200),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: [
                const Text(
                  'Escala de interfaz (80% – 150%)',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: BoxHomeTokens.slate700,
                  ),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    BoxHomeButton(
                      label: '−',
                      small: true,
                      onPressed: controller.uiScalePercent <= 80
                          ? null
                          : controller.zoomOut,
                    ),
                    BoxHomePill(
                      text: '${controller.uiScalePercent}%',
                      tone: BoxHomePillTone.slate,
                    ),
                    BoxHomeButton(
                      label: '+',
                      small: true,
                      onPressed: controller.uiScalePercent >= 150
                          ? null
                          : controller.zoomIn,
                    ),
                    BoxHomeButton(
                      label: '100%',
                      small: true,
                      onPressed: controller.uiScalePercent == 100
                          ? null
                          : controller.resetZoom,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final mainGrid = singleCol
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              shareCard,
              const SizedBox(height: 18),
              driveCard,
            ],
          )
        : IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: shareCard),
                const SizedBox(width: 18),
                Expanded(child: driveCard),
              ],
            ),
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (controller.inlineFindOpen)
          BrowserFindBar(
            controller: controller,
            matchCount: 3,
            totalCount: 3,
            hintText: 'Buscar en Compartir y Ajustes...',
          ),
        mainGrid,
        const SizedBox(height: 18),
        browserUxCard,
      ],
    );
  }
}

class _SettingsKvRow extends StatelessWidget {
  const _SettingsKvRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: BoxHomeTokens.slate50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: BoxHomeTokens.slate200),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: BoxHomeTokens.slate600,
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: BoxHomeTokens.slate900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
