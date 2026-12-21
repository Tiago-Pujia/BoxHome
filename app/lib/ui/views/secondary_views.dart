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
import '../../data/drive/drive_credentials_store.dart' show BoxHomeAppearance;
import '../../data/local/boxhome_database.dart';
import '../../data/models/inventory_models.dart';
import '../../state/boxhome_controller.dart';
import '../modals/inventory_modals.dart';
import '../widgets/boxhome_primitives.dart';
import '../widgets/browser_ux_widgets.dart';

/// Vista de Escáner QR y Acceso Manual.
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
    final binding = widget.controller.driveBinding;
    final showInvite =
        !_cameraActive &&
        binding != null &&
        binding.folderId.isNotEmpty;
    final viewfinder = Container(
      constraints: const BoxConstraints(minHeight: 310),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [BoxHomeFixedColors.slate900, BoxHomeFixedColors.slate800],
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
                        color: BoxHomeFixedColors.slate900,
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
          else if (showInvite)
            // Por defecto se muestra la invitación real para unirse a este
            // inventario: otro celular la escanea directo desde la pantalla.
            Container(
              width: 170,
              height: 170,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: BoxHomeFixedColors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: const Color(0xB3FBBF24),
                  width: 2,
                ),
              ),
              alignment: Alignment.center,
              child: BoxHomeQrView(
                data: widget.controller.shareInviteUri,
                size: 146,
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
                backgroundColor: BoxHomeFixedColors.slate900,
              ),
            ),
          const SizedBox(height: 14),
          Text(
            _cameraActive
                ? 'Cámara activa · Apuntá al QR'
                : showInvite
                ? 'Invitación para unirse'
                : 'Lector de Código QR',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            showInvite
                ? 'Mostrá este QR para que otra persona abra este inventario. Para leer una etiqueta o una invitación, usá los botones de abajo.'
                : _supportsLiveCamera
                ? 'Escaneá la etiqueta de una caja o un QR de invitación familiar con la cámara o desde una imagen.'
                : 'Cargá una foto/captura de una etiqueta QR o de una invitación familiar, o abrí la caja por #ID.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: BoxHomeFixedColors.slate300, fontSize: 12.5),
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
          Text(
            'Si la etiqueta está gastada o estás desde la computadora sin cámara, escribí el número de caja (ej. #14), su nombre o un enlace boxhome://.',
            style: TextStyle(fontSize: 12.5, color: BoxHomeTokens.slate500),
          ),
          const SizedBox(height: 14),
          Text(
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
          Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Divider(height: 1, color: BoxHomeTokens.slate200),
          ),
          Text(
            'Enlaces directos compatibles:',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: BoxHomeTokens.slate600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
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

/// Vista de Etiquetas PDF.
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
            qrUri: controller.cajaDeepLinkUri(b.idCaja),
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
          Text(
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
              child: Text(
                'Rollo térmico portátil de 57 mm (compatible con rollos estándar 57/58 mm): imprime etiquetas continuas según la cantidad elegida por caja.',
                style: TextStyle(fontSize: 12.5, color: BoxHomeTokens.slate600),
              ),
            )
          else ...[
            Text(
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
          const SizedBox(height: 14),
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
                ? Padding(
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
                      return _PdfBoxSelectableRow(
                        key: ValueKey(b.idCaja),
                        box: b,
                        almacenUbicacion: alm?.ubicacion,
                        checked: checked,
                        copies: copies,
                        onToggle: (next) =>
                            controller.togglePdfBoxSelection(b.idCaja, next),
                        onChangeCopies: (nextCopies) =>
                            controller.setPdfBoxCopies(b.idCaja, nextCopies),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 8),
          Text(
            summaryText,
            style: TextStyle(fontSize: 12.5, color: BoxHomeTokens.slate500),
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

    return LayoutBuilder(
      builder: (_, constraints) {
        final controlsWidth = (constraints.maxWidth * 0.42).clamp(430.0, 490.0);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: controlsWidth, child: controlsCard),
            const SizedBox(width: 18),
            Expanded(child: previewStage),
          ],
        );
      },
    );
  }
}

class _PdfBoxSelectableRow extends StatefulWidget {
  const _PdfBoxSelectableRow({
    super.key,
    required this.box,
    required this.almacenUbicacion,
    required this.checked,
    required this.copies,
    required this.onToggle,
    required this.onChangeCopies,
  });

  final CajaRecord box;
  final String? almacenUbicacion;
  final bool checked;
  final int copies;
  final ValueChanged<bool> onToggle;
  final ValueChanged<int> onChangeCopies;

  @override
  State<_PdfBoxSelectableRow> createState() => _PdfBoxSelectableRowState();
}

class _PdfBoxSelectableRowState extends State<_PdfBoxSelectableRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final checked = widget.checked;
    final bgColor = checked
        ? (_hovered ? BoxHomeTokens.amber100 : BoxHomeTokens.amber50)
        : (_hovered ? BoxHomeTokens.slate100 : BoxHomeTokens.surface);
    final borderColor = checked
        ? BoxHomeTokens.amber600
        : (_hovered ? BoxHomeTokens.slate300 : BoxHomeTokens.slate200);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Container(
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.onToggle(!checked),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      Checkbox(
                        value: checked,
                        visualDensity: VisualDensity.compact,
                        onChanged: (v) => widget.onToggle(v ?? false),
                      ),
                      BoxHomePill(
                        text: '#${widget.box.idCaja}',
                        tone: BoxHomePillTone.id,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.box.nombre,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (widget.almacenUbicacion != null)
                              Text(
                                widget.almacenUbicacion!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: BoxHomeTokens.slate500,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (checked)
              Padding(
                padding: const EdgeInsets.only(right: 9),
                child: Container(
                  decoration: BoxDecoration(
                    color: BoxHomeTokens.surface,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: BoxHomeTokens.slate300),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        onTap: widget.copies <= 1
                            ? null
                            : () => widget.onChangeCopies(widget.copies - 1),
                        borderRadius: const BorderRadius.horizontal(
                          left: Radius.circular(6),
                        ),
                        child: const SizedBox(
                          width: 24,
                          height: 24,
                          child: Center(
                            child: Text(
                              '−',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          '${widget.copies}',
                          style: const TextStyle(
                            fontFamily: BoxHomeTokens.fontMono,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: widget.copies >= 50
                            ? null
                            : () => widget.onChangeCopies(widget.copies + 1),
                        borderRadius: const BorderRadius.horizontal(
                          right: Radius.circular(6),
                        ),
                        child: const SizedBox(
                          width: 24,
                          height: 24,
                          child: Center(
                            child: Text(
                              '+',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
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

    final isLetter = controller.pdfPaper == 'letter';
    final sheetMaxWidth = isThermal
        ? (isMobile ? 240.0 : 248.0)
        : (isLetter ? 700.0 : 680.0);
    final sheetMinHeight = isMobile
        ? 0.0
        : (isThermal ? 320.0 : (isLetter ? 790.0 : 760.0));
    final sheetPadding = isThermal
        ? const EdgeInsets.symmetric(horizontal: 10, vertical: 12)
        : EdgeInsets.all(isMobile ? 12 : 20);
    final sheetRadius = isThermal ? 4.0 : (isMobile ? 10.0 : 0.0);

    return Container(
      padding: EdgeInsets.all(isMobile ? 10 : 16),
      decoration: BoxDecoration(
        color: BoxHomeTokens.slate200,
        borderRadius: BorderRadius.circular(BoxHomeTokens.radiusLg),
      ),
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: sheetMaxWidth,
          minHeight: sheetMinHeight,
        ),
        child: Container(
          padding: sheetPadding,
          decoration: BoxDecoration(
            color: BoxHomeFixedColors.surface,
            borderRadius: BorderRadius.circular(sheetRadius),
            boxShadow: const [
              BoxShadow(
                color: Color(0x290F172A),
                blurRadius: 30,
                offset: Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.only(bottom: 6),
                decoration: const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: BoxHomeFixedColors.slate200),
                  ),
                ),
                child: isThermal
                    ? Column(
                        children: [
                          const Text(
                            'BoxHome · Etiquetas',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: BoxHomeFixedColors.slate500,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$paperName · $tplName${totalLabels > 0 ? ' · $totalLabels etiqueta(s)' : ''}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 10,
                              color: BoxHomeFixedColors.slate500,
                            ),
                          ),
                        ],
                      )
                    : Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 8,
                        runSpacing: 2,
                        children: [
                          const Text(
                            'BoxHome · Etiquetas',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: BoxHomeFixedColors.slate500,
                            ),
                          ),
                          Text(
                            '$paperName · $tplName${totalLabels > 0 ? ' · $totalLabels etiqueta(s)' : ''}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: BoxHomeFixedColors.slate500,
                            ),
                          ),
                        ],
                      ),
              ),
              SizedBox(height: isMobile ? 10 : 12),
              if (expandedLabels.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(36),
                  child: Text(
                    'Seleccioná al menos una caja activa para generar la vista previa.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: BoxHomeFixedColors.slate500),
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

    Widget buildIdBadge(int idCaja) {
      if (isThermal) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          decoration: BoxDecoration(
            color: BoxHomeFixedColors.slate900,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: BoxHomeFixedColors.slate900),
          ),
          child: Text(
            '#$idCaja',
            style: const TextStyle(
              fontFamily: BoxHomeTokens.fontMono,
              fontWeight: FontWeight.w700,
              fontSize: 16,
              color: Colors.white,
            ),
          ),
        );
      }
      return Container(
        padding: isLarge
            ? (isMobile
                  ? const EdgeInsets.symmetric(horizontal: 12, vertical: 3)
                  : const EdgeInsets.symmetric(horizontal: 14, vertical: 4))
            : const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        decoration: BoxDecoration(
          color: BoxHomeFixedColors.amber100,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: BoxHomeFixedColors.amber500),
        ),
        child: Text(
          '#$idCaja',
          style: TextStyle(
            fontFamily: BoxHomeTokens.fontMono,
            fontWeight: FontWeight.w700,
            fontSize: isLarge ? (isMobile ? 20 : 24) : 13,
            color: BoxHomeFixedColors.amber700,
          ),
        ),
      );
    }

    Widget buildLocationRow(String ubicacion, {required bool centered}) {
      final fontSize = isThermal
          ? 11.0
          : (isLarge ? (isMobile ? 13.5 : 16.0) : 11.5);
      final iconSize = isLarge ? (isMobile ? 15.0 : 17.5) : 13.0;
      return Row(
        mainAxisSize: centered ? MainAxisSize.min : MainAxisSize.max,
        mainAxisAlignment: centered
            ? MainAxisAlignment.center
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            Icons.push_pin_rounded,
            size: iconSize,
            color: BoxHomeFixedColors.red500,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              ubicacion,
              textAlign: centered ? TextAlign.center : TextAlign.start,
              style: TextStyle(
                fontSize: fontSize,
                color: BoxHomeFixedColors.slate600,
              ),
            ),
          ),
        ],
      );
    }

    Widget buildLabel(CajaRecord box) {
      final alm = controller.db?.getAlmacenById(box.idAlmacen);
      final uri = 'boxhome://caja/${box.idCaja}';
      final qrData = controller.cajaDeepLinkUri(box.idCaja);
      final qrSize = isThermal
          ? 96.0
          : (isLarge
                ? (isMobile ? 132.0 : 165.0)
                : (isCompact ? (isMobile ? 64.0 : 52.0) : 72.0));
      final labelPadding = isThermal
          ? const EdgeInsets.symmetric(horizontal: 8, vertical: 10)
          : (isLarge
                ? EdgeInsets.all(isMobile ? 16 : 24)
                : (isCompact && !isMobile
                      ? const EdgeInsets.all(7)
                      : const EdgeInsets.all(10)));
      final radius = isThermal ? 6.0 : 10.0;
      final strokeWidth = isLarge ? 2.0 : 1.5;

      Widget content;
      if (isThermal) {
        content = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            BoxHomeQrView(data: qrData, size: qrSize, marginModules: 1),
            const SizedBox(height: 6),
            buildIdBadge(box.idCaja),
            const SizedBox(height: 4),
            Text(
              box.nombre,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                height: 1.2,
                color: BoxHomeFixedColors.slate900,
              ),
            ),
            if (controller.pdfIncludeLocation && alm != null) ...[
              const SizedBox(height: 3),
              buildLocationRow(alm.ubicacion, centered: true),
            ],
            const SizedBox(height: 3),
            Text(
              uri,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: BoxHomeTokens.fontMono,
                fontSize: 10,
                color: BoxHomeFixedColors.slate500,
              ),
            ),
          ],
        );
      } else if (isLarge && isMobile) {
        content = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            BoxHomeQrView(data: qrData, size: qrSize, marginModules: 1),
            const SizedBox(height: 12),
            buildIdBadge(box.idCaja),
            const SizedBox(height: 6),
            Text(
              box.nombre,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 20,
                height: 1.2,
                color: BoxHomeFixedColors.slate900,
              ),
            ),
            if (controller.pdfIncludeLocation && alm != null) ...[
              const SizedBox(height: 4),
              buildLocationRow(alm.ubicacion, centered: true),
            ],
            const SizedBox(height: 3),
            Text(
              uri,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: BoxHomeTokens.fontMono,
                fontSize: 10.5,
                color: BoxHomeFixedColors.slate500,
              ),
            ),
          ],
        );
      } else {
        content = Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            BoxHomeQrView(data: qrData, size: qrSize, marginModules: 1),
            SizedBox(width: isLarge ? 24 : (isCompact && !isMobile ? 7 : 10)),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  buildIdBadge(box.idCaja),
                  SizedBox(height: isLarge ? 10 : 4),
                  Text(
                    box.nombre,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                      color: BoxHomeFixedColors.slate900,
                      fontSize: isLarge
                          ? 28
                          : (isCompact && !isMobile ? 12 : 14.5),
                    ),
                  ),
                  if (controller.pdfIncludeLocation && alm != null) ...[
                    SizedBox(height: isLarge ? 6 : 3),
                    buildLocationRow(alm.ubicacion, centered: false),
                  ],
                  const SizedBox(height: 3),
                  Text(
                    uri,
                    style: const TextStyle(
                      fontFamily: BoxHomeTokens.fontMono,
                      fontSize: 10.5,
                      color: BoxHomeFixedColors.slate500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      }

      return CustomPaint(
        foregroundPainter: _DashedRRectBorderPainter(
          color: BoxHomeFixedColors.slate400,
          strokeWidth: strokeWidth,
          radius: radius,
          dashLength: 6.0,
          gapLength: 4.5,
        ),
        child: Container(
          padding: labelPadding,
          decoration: BoxDecoration(
            color: BoxHomeFixedColors.surface,
            borderRadius: BorderRadius.circular(radius),
          ),
          child: content,
        ),
      );
    }

    if (cols == 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            if (i > 0) SizedBox(height: isMobile ? 8 : 10),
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

class _DashedRRectBorderPainter extends CustomPainter {
  const _DashedRRectBorderPainter({
    required this.color,
    required this.strokeWidth,
    required this.radius,
    required this.dashLength,
    required this.gapLength,
  });

  final Color color;
  final double strokeWidth;
  final double radius;
  final double dashLength;
  final double gapLength;

  @override
  void paint(Canvas canvas, Size size) {
    final inset = strokeWidth / 2;
    final rect = Rect.fromLTWH(
      inset,
      inset,
      (size.width - strokeWidth).clamp(0.0, double.infinity),
      (size.height - strokeWidth).clamp(0.0, double.infinity),
    );
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    final path = Path()..addRRect(rrect);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = (distance + dashLength).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRectBorderPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.radius != radius ||
        oldDelegate.dashLength != dashLength ||
        oldDelegate.gapLength != gapLength;
  }
}

/// Vista de Archivados / Papelera.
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
                            ? BoxHomeTokens.inkSurface
                            : BoxHomeTokens.surface,
                        borderRadius: BorderRadius.circular(
                          BoxHomeTokens.radiusPill,
                        ),
                        border: Border.all(
                          color: controller.trashFilter == chip.$1
                              ? BoxHomeTokens.inkSurface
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
          BoxHomeCard(
            child: Text(
              'La papelera está vacía en esta categoría.',
              style: TextStyle(color: BoxHomeTokens.slate500),
            ),
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final r in filtered)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 13,
                  ),
                  decoration: BoxDecoration(
                    color: BoxHomeTokens.surface,
                    borderRadius: BorderRadius.circular(BoxHomeTokens.radiusMd),
                    border: Border.all(color: BoxHomeTokens.slate200),
                    boxShadow: BoxHomeTokens.cardShadow,
                  ),
                  child: LayoutBuilder(
                    builder: (_, rowConstraints) {
                      final infoCol = Column(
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
                            style: TextStyle(
                              fontSize: 12.5,
                              color: BoxHomeTokens.slate500,
                            ),
                          ),
                        ],
                      );

                      final actionButtons = Wrap(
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
                      );

                      if (rowConstraints.maxWidth >= 600) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(child: infoCol),
                            const SizedBox(width: 16),
                            actionButtons,
                          ],
                        );
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          infoCol,
                          const SizedBox(height: 10),
                          actionButtons,
                        ],
                      );
                    },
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

/// Vista de Compartir y Ajustes,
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

    // Compartir y personas solo tienen sentido con un inventario en Drive.
    final linked = controller.driveBinding != null;
    final shareCard =
        linked ? _ShareInventoryCard(controller: controller) : null;
    final membersCard = linked && !controller.isReadOnlyGuest
        ? _SharedMembersSection(controller: controller)
        : null;
    final driveCard = _DriveSettingsCard(controller: controller);
    final appearanceCard = _AppearanceSettingsCard(
      controller: controller,
      isMobile: isMobile,
    );
    final updatesCard = _UpdatesSettingsCard(controller: controller);

    final Widget content;
    if (singleCol) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (shareCard != null) ...[
            shareCard,
            const SizedBox(height: 18),
          ],
          if (membersCard != null) ...[
            membersCard,
            const SizedBox(height: 18),
          ],
          driveCard,
          const SizedBox(height: 18),
          appearanceCard,
          const SizedBox(height: 18),
          updatesCard,
        ],
      );
    } else if (shareCard == null) {
      // Sin inventario vinculado: Google Drive y Apariencia lado a lado.
      content = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                driveCard,
                const SizedBox(height: 18),
                updatesCard,
              ],
            ),
          ),
          const SizedBox(width: 18),
          Expanded(child: appearanceCard),
        ],
      );
    } else {
      content = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                shareCard,
                if (membersCard != null) ...[
                  const SizedBox(height: 18),
                  membersCard,
                ],
                // Debajo de Personas con acceso, para equilibrar las columnas.
                const SizedBox(height: 18),
                updatesCard,
              ],
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                driveCard,
                const SizedBox(height: 18),
                appearanceCard,
              ],
            ),
          ),
        ],
      );
    }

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
        content,
      ],
    );
  }
}

/// Encabezado común de las tarjetas de Compartir y Ajustes.
class _SettingsCardHeader extends StatelessWidget {
  const _SettingsCardHeader({
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              trailing!,
            ],
          ],
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            style: TextStyle(
              fontSize: 12.5,
              color: BoxHomeTokens.slate500,
              height: 1.35,
            ),
          ),
        ],
      ],
    );
  }
}

/// Subtítulo pequeño para agrupar acciones dentro de una tarjeta.
class _SettingsGroupLabel extends StatelessWidget {
  const _SettingsGroupLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          color: BoxHomeTokens.slate500,
        ),
      ),
    );
  }
}

class _ShareInventoryCard extends StatelessWidget {
  const _ShareInventoryCard({required this.controller});

  final BoxHomeController controller;

  Future<void> _saveQrPng() async {
    final shareUri = controller.shareInviteUri;
    try {
      final pngBytes = BoxHomeQr.renderPngBytes(shareUri, targetSizePx: 640);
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
  }

  void _copyLink() {
    Clipboard.setData(ClipboardData(text: controller.shareInviteUri));
    controller.showToast('Enlace de invitación copiado.');
  }

  @override
  Widget build(BuildContext context) {
    final shareUri = controller.shareInviteUri;

    final qr = Container(
      width: 164,
      height: 164,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: BoxHomeTokens.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: BoxHomeTokens.slate200, width: 1.5),
        boxShadow: BoxHomeTokens.cardShadow,
      ),
      alignment: Alignment.center,
      child: BoxHomeQrView(data: shareUri, size: 140),
    );

    final linkBox = Container(
      padding: const EdgeInsets.only(left: 12, right: 4, top: 4, bottom: 4),
      decoration: BoxDecoration(
        color: BoxHomeTokens.slate100,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: BoxHomeTokens.slate200),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              shareUri,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: BoxHomeTokens.fontMono,
                fontSize: 12,
                color: BoxHomeTokens.slate700,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Copiar enlace',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.copy_rounded,
              size: 16,
              color: BoxHomeTokens.slate600,
            ),
            onPressed: _copyLink,
          ),
        ],
      ),
    );

    final actions = Row(
      children: [
        Expanded(
          child: BoxHomeButton(
            label: 'Copiar enlace',
            small: true,
            expandWidth: true,
            leadingIcon: Icons.link_rounded,
            onPressed: _copyLink,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: BoxHomeButton(
            label: 'Guardar QR',
            small: true,
            expandWidth: true,
            leadingIcon: Icons.download_rounded,
            tooltip: 'Guardar imagen QR (.png)',
            onPressed: _saveQrPng,
          ),
        ),
      ],
    );

    final infoNote = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: BoxHomeTokens.emerald50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: BoxHomeTokens.emerald200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.visibility_outlined,
            size: 16,
            color: BoxHomeTokens.emerald700,
          ),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Quien escanee el QR puede ver cajas, objetos y fotos sin iniciar sesión. Para que también pueda editar, agregalo en "Personas con acceso".',
              style: TextStyle(
                fontSize: 12,
                color: BoxHomeTokens.emerald700,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );

    return BoxHomeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SettingsCardHeader(
            title: 'Compartir inventario',
            subtitle:
                'Escaneá el QR desde otro celular o compartí el enlace para abrir este mismo inventario.',
            trailing: BoxHomePill(
              text: 'Sin crear cuentas',
              tone: BoxHomePillTone.emerald,
            ),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 440) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(child: qr),
                    const SizedBox(height: 14),
                    linkBox,
                    const SizedBox(height: 10),
                    actions,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  qr,
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const _SettingsGroupLabel('Enlace de invitación'),
                        linkBox,
                        const SizedBox(height: 10),
                        actions,
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          infoNote,
        ],
      ),
    );
  }
}

class _DriveSettingsCard extends StatelessWidget {
  const _DriveSettingsCard({required this.controller});

  final BoxHomeController controller;

  @override
  Widget build(BuildContext context) {
    final binding = controller.driveBinding;
    final session = controller.sessionTokens;
    final oauth = controller.oauthConfig;
    final credentialsReady = oauth.hasDesktopClient || oauth.hasAndroidClient;

    final statusPill = !controller.isOnline
        ? const BoxHomePill(text: 'Sin red', tone: BoxHomePillTone.danger)
        : controller.isReadOnlyGuest
            ? const BoxHomePill(
                text: 'Solo lectura',
                tone: BoxHomePillTone.id,
              )
            : controller.isDriveFolderLinked
                ? const BoxHomePill(
                    text: 'Conectada',
                    tone: BoxHomePillTone.emerald,
                  )
                : const BoxHomePill(
                    text: 'Sin conectar',
                    tone: BoxHomePillTone.slate,
                  );

    // Acciones principales según el estado de sesión / carpeta.
    final mainActions = <Widget>[];
    void addAction(Widget w) {
      if (mainActions.isNotEmpty) mainActions.add(const SizedBox(height: 8));
      mainActions.add(w);
    }

    if (!controller.isSignedIn) {
      addAction(
        BoxHomeButton(
          label: controller.isReadOnlyGuest
              ? 'Iniciar sesión con Google para editar'
              : 'Conectar con Google Drive',
          variant: BoxHomeButtonVariant.primary,
          expandWidth: true,
          leadingIcon: Icons.login_rounded,
          onPressed: controller.signInWithGoogleDrive,
        ),
      );
      if (binding != null) {
        addAction(
          BoxHomeButton(
            label: 'Actualizar desde Google Drive',
            expandWidth: true,
            leadingIcon: Icons.sync_rounded,
            onPressed: controller.refreshFromDrive,
          ),
        );
      }
    } else {
      if (controller.pendingPickerFolderId != null) {
        addAction(
          BoxHomeButton(
            label: 'Confirmar carpeta compartida',
            variant: BoxHomeButtonVariant.primary,
            expandWidth: true,
            leadingIcon: Icons.folder_shared_outlined,
            onPressed: () => controller.authorizeSharedFolderViaPicker(),
          ),
        );
      }
      if (binding != null) {
        addAction(
          BoxHomeButton(
            label: 'Sincronizar ahora',
            expandWidth: true,
            leadingIcon: Icons.sync_rounded,
            onPressed: controller.refreshFromDrive,
          ),
        );
      }
      if (binding == null && controller.pendingPickerFolderId == null) {
        addAction(
          BoxHomeButton(
            label: 'Crear inventario en Google Drive',
            variant: BoxHomeButtonVariant.primary,
            expandWidth: true,
            leadingIcon: Icons.add_to_drive_outlined,
            onPressed: () => controller.setUpInventoryAfterSignIn(
              askBeforeCreating: false,
            ),
          ),
        );
        addAction(
          BoxHomeButton(
            label: 'Me invitaron: escanear QR',
            expandWidth: true,
            leadingIcon: Icons.qr_code_scanner_rounded,
            onPressed: controller.chooseInvitedInventory,
          ),
        );
      } else if (binding != null) {
        addAction(
          BoxHomeButton(
            label: 'Cambiar de inventario',
            variant: BoxHomeButtonVariant.outline,
            expandWidth: true,
            leadingIcon: Icons.drive_folder_upload_outlined,
            onPressed: () => showDriveFolderSetupModal(context, controller),
          ),
        );
      }
    }
    if (binding != null) {
      addAction(
        BoxHomeButton(
          label: 'Abrir carpeta en Google Drive',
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
      );
    }

    return BoxHomeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SettingsCardHeader(
            title: 'Google Drive',
            subtitle: 'Dónde se guarda y sincroniza tu inventario.',
            trailing: statusPill,
          ),
          const SizedBox(height: 14),
          _SettingsKvRow(
            label: 'Carpeta',
            value: binding?.folderName ?? 'Sin vincular todavía',
          ),
          const SizedBox(height: 8),
          _SettingsKvRow(
            label: 'Cuenta Google',
            value: session?.accountEmail ??
                (controller.isSignedIn
                    ? 'Sesión activa'
                    : controller.isReadOnlyGuest
                        ? 'Invitado (solo lectura)'
                        : 'No autenticada'),
          ),
          const SizedBox(height: 8),
          _SettingsKvRow(
            label: 'Última actualización',
            value: formatShortDateIso(binding?.lastSyncAtIso),
          ),
          const SizedBox(height: 16),
          const _SettingsGroupLabel('Carpeta'),
          ...mainActions,
          // Las compilaciones oficiales ya traen las credenciales: esta
          // sección solo aparece si la app se compiló sin ellas.
          if (!credentialsReady) ...[
            const SizedBox(height: 16),
            const _SettingsGroupLabel('Credenciales de Google'),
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
          ],
          if (controller.isSignedIn || controller.isReadOnlyGuest) ...[
            const SizedBox(height: 16),
            Divider(height: 1, color: BoxHomeTokens.slate200),
            const SizedBox(height: 16),
            BoxHomeButton(
              label: controller.isSignedIn
                  ? 'Cerrar sesión y desvincular dispositivo'
                  : 'Salir del inventario compartido',
              variant: BoxHomeButtonVariant.dangerOutline,
              expandWidth: true,
              leadingIcon: Icons.logout_rounded,
              onPressed: controller.disconnectGoogleDrive,
            ),
          ],
        ],
      ),
    );
  }
}

class _AppearanceSettingsCard extends StatelessWidget {
  const _AppearanceSettingsCard({
    required this.controller,
    required this.isMobile,
  });

  final BoxHomeController controller;

  /// En móvil no hay teclado ni mouse: no se mencionan los atajos.
  final bool isMobile;

  @override
  Widget build(BuildContext context) {
    return BoxHomeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SettingsCardHeader(
            title: isMobile ? 'Apariencia' : 'Navegación y Apariencia',
            subtitle: isMobile
                ? 'Tema, tamaño y controles de la barra superior.'
                : 'Los atajos estilo navegador (Mouse 4/5, Alt+←/→, Ctrl+K, Ctrl+F, F5 y Ctrl + +/-/0) están siempre activos.',
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: BoxHomeTokens.slate50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: BoxHomeTokens.slate200),
            ),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => controller.setShowBrowserToolbar(
                      !controller.showBrowserToolbar,
                    ),
                    child: Text(
                      'Mostrar controles (← → ↻) en la barra superior',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: BoxHomeTokens.slate800,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Switch(
                  value: controller.showBrowserToolbar,
                  activeTrackColor: BoxHomeTokens.amber600,
                  onChanged: controller.setShowBrowserToolbar,
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                Text(
                  'Tema de la interfaz',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: BoxHomeTokens.slate800,
                  ),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final option in const [
                      (
                        BoxHomeAppearance.system,
                        'Sistema',
                        Icons.brightness_auto_outlined,
                      ),
                      (
                        BoxHomeAppearance.light,
                        'Claro',
                        Icons.light_mode_outlined,
                      ),
                      (
                        BoxHomeAppearance.dark,
                        'Oscuro',
                        Icons.dark_mode_outlined,
                      ),
                    ])
                      BoxHomeButton(
                        label: option.$2,
                        small: true,
                        leadingIcon: option.$3,
                        tooltip: option.$1 == BoxHomeAppearance.system
                            ? 'Seguir el tema del sistema operativo'
                            : 'Usar siempre el tema ${option.$2.toLowerCase()}',
                        variant: controller.appearance == option.$1
                            ? BoxHomeButtonVariant.dark
                            : BoxHomeButtonVariant.outline,
                        onPressed: () => controller.setAppearance(option.$1),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                Text(
                  'Escala de interfaz (80% – 150%)',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: BoxHomeTokens.slate800,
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
                      tooltip: 'Reducir (Ctrl + -)',
                      onPressed: controller.uiScalePercent <= 80
                          ? null
                          : controller.zoomOut,
                    ),
                    SizedBox(
                      width: 52,
                      child: Center(
                        child: BoxHomePill(
                          text: '${controller.uiScalePercent}%',
                          tone: BoxHomePillTone.id,
                        ),
                      ),
                    ),
                    BoxHomeButton(
                      label: '+',
                      small: true,
                      tooltip: 'Ampliar (Ctrl + +)',
                      onPressed: controller.uiScalePercent >= 150
                          ? null
                          : controller.zoomIn,
                    ),
                    BoxHomeButton(
                      label: 'Restablecer',
                      small: true,
                      tooltip: 'Volver a 100% (Ctrl + 0)',
                      onPressed: controller.uiScalePercent == 100
                          ? null
                          : controller.resetZoom,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                Text(
                  'Introducción a BoxHome',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: BoxHomeTokens.slate800,
                  ),
                ),
                BoxHomeButton(
                  label: 'Ver introducción',
                  small: true,
                  leadingIcon: Icons.auto_stories_outlined,
                  onPressed: controller.reopenOnboarding,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Versión instalada y aviso de nuevas versiones en GitHub Releases.
class _UpdatesSettingsCard extends StatelessWidget {
  const _UpdatesSettingsCard({required this.controller});

  final BoxHomeController controller;

  @override
  Widget build(BuildContext context) {
    final update = controller.availableUpdate;
    final checking = controller.isCheckingUpdates;
    final String status;
    if (checking) {
      status = 'Buscando…';
    } else if (update != null) {
      status = 'Disponible: ${update.version}';
    } else if (controller.updateCheckError != null) {
      status = 'No se pudo comprobar';
    } else if (controller.lastUpdateCheckAt != null) {
      status = 'Estás al día';
    } else {
      status = 'Sin comprobar';
    }

    return BoxHomeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SettingsCardHeader(
            title: 'Versión y actualizaciones',
            subtitle:
                'Las versiones nuevas se publican gratis en GitHub Releases. '
                'Para buscarlas solo se consulta GitHub, sin enviar datos de tu inventario.',
          ),
          const SizedBox(height: 14),
          _SettingsKvRow(
            label: 'Versión instalada',
            value: controller.installedVersion,
          ),
          const SizedBox(height: 8),
          _SettingsKvRow(label: 'Última versión', value: status),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: BoxHomeTokens.slate50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: BoxHomeTokens.slate200),
            ),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => controller.setUpdateChecksEnabled(
                      !controller.updateChecksEnabled,
                    ),
                    child: Text(
                      'Avisarme cuando haya una versión nueva',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: BoxHomeTokens.slate800,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Switch(
                  value: controller.updateChecksEnabled,
                  activeTrackColor: BoxHomeTokens.amber600,
                  onChanged: controller.setUpdateChecksEnabled,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (update != null)
                BoxHomeButton(
                  label: 'Descargar ${update.version} ↗',
                  small: true,
                  variant: BoxHomeButtonVariant.primary,
                  leadingIcon: Icons.download_rounded,
                  onPressed: controller.openUpdateDownload,
                ),
              BoxHomeButton(
                label: checking ? 'Buscando…' : 'Buscar actualizaciones',
                small: true,
                leadingIcon: Icons.update_rounded,
                onPressed: checking || !controller.canCheckForUpdates
                    ? null
                    : () => controller.checkForUpdates(manual: true),
              ),
            ],
          ),
        ],
      ),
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
            style: TextStyle(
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
              style: TextStyle(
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

class _SharedMembersSection extends StatelessWidget {
  const _SharedMembersSection({required this.controller});

  final BoxHomeController controller;

  String _roleLabel(String role) => switch (role) {
    'owner' => 'Propietario',
    'organizer' || 'fileOrganizer' || 'writer' => 'Editor',
    'commenter' => 'Comentarista',
    _ => 'Lector',
  };

  @override
  Widget build(BuildContext context) {
    final members = controller.sharedMembers;
    final loading = controller.isLoadingSharedMembers;
    final binding = controller.driveBinding;

    Future<void> onAddPerson() async {
      if (binding == null) {
        if (controller.isSignedIn) {
          await controller.setUpInventoryAfterSignIn(askBeforeCreating: false);
          if (controller.driveBinding != null && context.mounted) {
            await showShareWithPersonModal(context, controller);
          }
        } else {
          controller.showToast(
            'Tocá "Conectar con Google Drive" para poder agregar personas.',
            isError: true,
          );
        }
        return;
      }
      showShareWithPersonModal(context, controller);
    }

    return BoxHomeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SettingsCardHeader(
            title: members.isEmpty
                ? 'Personas con acceso'
                : 'Personas con acceso (${members.length})',
            subtitle:
                'Pueden ver y editar el inventario iniciando sesión con su cuenta de Google.',
            trailing: binding == null || !controller.isSignedIn
                ? null
                : IconButton(
                    tooltip: 'Actualizar lista',
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 28, minHeight: 28),
                    icon: loading
                        ? SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: BoxHomeTokens.amber600,
                            ),
                          )
                        : Icon(
                            Icons.sync_rounded,
                            size: 16,
                            color: BoxHomeTokens.slate500,
                          ),
                    onPressed: loading
                        ? null
                        : () => controller.refreshSharedMembers(silent: false),
                  ),
          ),
          const SizedBox(height: 12),
          if (binding == null)
            Text(
              'Vinculá una carpeta de Google Drive para invitar a otras personas.',
              style: TextStyle(fontSize: 12, color: BoxHomeTokens.slate500),
            )
          else if (loading && members.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: Text(
                'Cargando personas con acceso...',
                style: TextStyle(fontSize: 12, color: BoxHomeTokens.slate500),
              ),
            )
          else if (members.isEmpty)
            Text(
              'Todavía no invitaste a nadie.',
              style: TextStyle(fontSize: 12, color: BoxHomeTokens.slate500),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < members.length; i++) ...[
                  if (i > 0) const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: BoxHomeTokens.surface,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: BoxHomeTokens.slate200),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          members[i].isOwner
                              ? Icons.verified_user_outlined
                              : Icons.person_outline_rounded,
                          size: 16,
                          color: members[i].isOwner
                              ? BoxHomeTokens.amber600
                              : BoxHomeTokens.slate500,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                members[i].emailAddress ?? members[i].displayLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: BoxHomeTokens.slate800,
                                ),
                              ),
                              if (members[i].displayName != null &&
                                  members[i].displayName!.isNotEmpty &&
                                  members[i].emailAddress != null &&
                                  members[i].displayName!.toLowerCase() !=
                                      members[i].emailAddress!.toLowerCase())
                                Text(
                                  members[i].displayName!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: BoxHomeTokens.slate500,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        BoxHomePill(
                          text: _roleLabel(members[i].role),
                          tone: members[i].isOwner
                              ? BoxHomePillTone.emerald
                              : BoxHomePillTone.slate,
                        ),
                        if (!members[i].isOwner) ...[
                          const SizedBox(width: 4),
                          IconButton(
                            tooltip: 'Quitar acceso',
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 26,
                              minHeight: 26,
                            ),
                            icon: Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: BoxHomeTokens.slate500,
                            ),
                            onPressed: () =>
                                controller.revokeSharedMember(members[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          const SizedBox(height: 12),
          BoxHomeButton(
            label: 'Agregar persona',
            variant: binding != null
                ? BoxHomeButtonVariant.primary
                : BoxHomeButtonVariant.outline,
            expandWidth: true,
            leadingIcon: Icons.person_add_alt_1_rounded,
            onPressed: onAddPerson,
          ),
        ],
      ),
    );
  }
}
