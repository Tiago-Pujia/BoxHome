import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/boxhome_tokens.dart';
import '../../data/photos/photo_cache_and_sync_service.dart';
import '../../data/photos/photo_processor.dart';
import '../../state/boxhome_controller.dart';
import 'boxhome_primitives.dart';

const List<(String scene, String label)> _kSampleVariants = [
  ('lights', 'Foto principal de ejemplo'),
  ('tools', 'Detalle / vista alternativa'),
  ('christmas_box', 'Etiqueta o accesorios'),
  ('warehouse', 'Vista general en caja'),
];

/// Miniatura `68×60` en la fila de producto (`.item-row__thumb` en `styles.css`).
/// Muestra únicamente la primera foto (portada) si ya está en caché local —sin
/// disparar descargas automáticas al abrir la caja— más la insignia `+N` si hay
/// varias fotos adjuntas.
class ItemCoverPhotoThumb extends StatelessWidget {
  const ItemCoverPhotoThumb({
    super.key,
    required this.controller,
    required this.photoIds,
    required this.onOpenGallery,
  });

  final BoxHomeController controller;
  final List<String> photoIds;
  final VoidCallback onOpenGallery;

  @override
  Widget build(BuildContext context) {
    if (photoIds.isEmpty) {
      return const EmptyItemPhotoThumb();
    }

    final coverId = photoIds.first;
    final cachedFile = controller.getCachedPhotoSync(coverId);
    final extraCount = photoIds.length - 1;
    final tooltipText = photoIds.length > 1
        ? 'Expandir fotos (${photoIds.length})'
        : 'Expandir foto';

    return Tooltip(
      message: tooltipText,
      child: InkWell(
        onTap: onOpenGallery,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 68,
          height: 60,
          decoration: BoxDecoration(
            color: BoxHomeTokens.slate50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: BoxHomeTokens.slate200),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (cachedFile != null)
                Image.file(
                  cachedFile,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const _UncachedThumbPlaceholder(),
                )
              else
                const _UncachedThumbPlaceholder(),
              if (extraCount > 0)
                Positioned(
                  right: 4,
                  bottom: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xD60F172A),
                      borderRadius: BorderRadius.circular(
                        BoxHomeTokens.radiusPill,
                      ),
                      border: Border.all(
                        color: const Color(0x40FFFFFF),
                      ),
                    ),
                    child: Text(
                      '+$extraCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UncachedThumbPlaceholder extends StatelessWidget {
  const _UncachedThumbPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: BoxHomeTokens.slate100,
      padding: const EdgeInsets.all(4),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.cloud_download_outlined,
            size: 16,
            color: BoxHomeTokens.amber700,
          ),
          SizedBox(height: 2),
          Text(
            'Ver foto',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: BoxHomeTokens.slate700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Selector de fotografías para modales de Almacén, Caja y Producto,
/// replicando `.photo-upload-box` de `prototipo/` con compresión automática
/// (`máx. 1600 px`, JPEG `80%`) y selección de `Portada` predeterminada.
class ModalPhotoPickerField extends StatefulWidget {
  const ModalPhotoPickerField({
    super.key,
    required this.controller,
    required this.label,
    required this.items,
    required this.onChanged,
    this.allowMultiple = false,
    this.sampleScene = 'generic',
  });

  final BoxHomeController controller;
  final String label;
  final List<DraftPhotoItem> items;
  final ValueChanged<List<DraftPhotoItem>> onChanged;
  final bool allowMultiple;
  final String sampleScene;

  @override
  State<ModalPhotoPickerField> createState() => _ModalPhotoPickerFieldState();
}

class _ModalPhotoPickerFieldState extends State<ModalPhotoPickerField> {
  bool _compressing = false;

  int get _maxAllowed => widget.allowMultiple ? kMaxPhotosPerProduct : 1;
  bool get _atLimit =>
      widget.allowMultiple && widget.items.length >= kMaxPhotosPerProduct;

  Future<void> _pickFilesFromDevice() async {
    if (_atLimit || _compressing) return;
    try {
      List<PlatformFile> files;
      if (widget.allowMultiple) {
        files = await FilePicker.pickFiles(type: FileType.image);
      } else {
        final single = await FilePicker.pickFile(type: FileType.image);
        files = single != null ? [single] : const [];
      }
      if (files.isEmpty) return;

      if (widget.allowMultiple) {
        final remaining = _maxAllowed - widget.items.length;
        if (remaining <= 0) {
          widget.controller.showToast(
            'Máximo $kMaxPhotosPerProduct fotos por producto.',
            isError: true,
          );
          return;
        }
        if (files.length > remaining) {
          widget.controller.showToast(
            'Solo se agregaron las primeras $remaining fotos (máx. $kMaxPhotosPerProduct).',
            isError: true,
          );
          files = files.sublist(0, remaining);
        }
      }

      setState(() => _compressing = true);
      final updated = List<DraftPhotoItem>.from(widget.items);

      for (final f in files) {
        final rawBytes = await f.readAsBytes();
        if (rawBytes.isEmpty) continue;

        final compressed = await PhotoProcessor.compressBytes(
          rawBytes,
          originalFilename: f.name,
        );
        final draft = DraftPhotoItem.pending(
          processed: compressed,
          caption: f.name,
        );
        if (widget.allowMultiple) {
          if (updated.length < _maxAllowed) updated.add(draft);
        } else {
          updated
            ..clear()
            ..add(draft);
        }
      }

      if (mounted) {
        widget.onChanged(updated);
      }
    } catch (e) {
      widget.controller.showToast(
        'No se pudo procesar la imagen: $e',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _compressing = false);
    }
  }

  void _addSamplePhoto() {
    if (_atLimit || _compressing) return;
    final updated = List<DraftPhotoItem>.from(widget.items);
    if (widget.allowMultiple) {
      final variant = _kSampleVariants[updated.length % _kSampleVariants.length];
      final sample = PhotoProcessor.generateSamplePhotoSync(
        scene: variant.$1,
        filename: 'ejemplo_${updated.length + 1}.jpg',
      );
      updated.add(
        DraftPhotoItem.pending(
          processed: sample,
          caption: '${variant.$2} (#${updated.length + 1})',
        ),
      );
    } else {
      final sample = PhotoProcessor.generateSamplePhotoSync(
        scene: widget.sampleScene,
        filename: 'ejemplo_${widget.sampleScene}.jpg',
      );
      updated
        ..clear()
        ..add(
          DraftPhotoItem.pending(
            processed: sample,
            caption: 'Foto de ejemplo adjunta',
          ),
        );
    }
    widget.onChanged(updated);
  }

  void _promoteToCover(int idx) {
    if (idx <= 0 || idx >= widget.items.length) return;
    final updated = List<DraftPhotoItem>.from(widget.items);
    final picked = updated.removeAt(idx);
    updated.insert(0, picked);
    widget.onChanged(updated);
  }

  void _removeAt(int idx) {
    if (idx < 0 || idx >= widget.items.length) return;
    final updated = List<DraftPhotoItem>.from(widget.items)..removeAt(idx);
    widget.onChanged(updated);
  }

  @override
  Widget build(BuildContext context) {
    final headerText = widget.allowMultiple
        ? '${widget.label} · ${widget.items.length}/$kMaxPhotosPerProduct'
        : widget.label;
    final pickBtnText = widget.allowMultiple
        ? (widget.items.isNotEmpty ? 'Agregar más fotos' : 'Elegir fotos')
        : 'Elegir foto';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: Text(
            headerText,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: BoxHomeTokens.slate700,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: BoxHomeTokens.slate50,
            borderRadius: BorderRadius.circular(BoxHomeTokens.radiusMd),
            border: Border.all(color: BoxHomeTokens.slate300, width: 1.4),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.items.isNotEmpty) ...[
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 210),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: widget.items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final entry = widget.items[idx];
                      final cached = entry.isExisting
                          ? widget.controller.getCachedPhotoSync(entry.fileId!)
                          : null;
                      return Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: BoxHomeTokens.surface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: BoxHomeTokens.slate200),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 68,
                              height: 52,
                              decoration: BoxDecoration(
                                color: BoxHomeTokens.slate100,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: BoxHomeTokens.slate200,
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: entry.processed != null
                                  ? Image.memory(
                                      entry.processed!.jpegBytes,
                                      fit: BoxFit.cover,
                                    )
                                  : (cached != null
                                        ? Image.file(
                                            cached,
                                            fit: BoxFit.cover,
                                          )
                                        : const Icon(
                                            Icons.image_outlined,
                                            size: 20,
                                            color: BoxHomeTokens.slate500,
                                          )),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      if (widget.allowMultiple && idx == 0)
                                        const BoxHomePill(
                                          text: 'Portada',
                                          tone: BoxHomePillTone.id,
                                        ),
                                      Text(
                                        entry.displayLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    entry.subtitleLabel,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: BoxHomeTokens.slate500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            if (widget.allowMultiple && idx > 0) ...[
                              BoxHomeButton(
                                label: 'Usar portada',
                                small: true,
                                onPressed: () => _promoteToCover(idx),
                              ),
                              const SizedBox(width: 6),
                            ],
                            BoxHomeButton(
                              label: 'Quitar',
                              small: true,
                              onPressed: () => _removeAt(idx),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  BoxHomeButton(
                    label: _compressing ? 'Comprimiendo...' : pickBtnText,
                    small: true,
                    leadingIcon: Icons.image_outlined,
                    onPressed: (_atLimit || _compressing)
                        ? null
                        : _pickFilesFromDevice,
                  ),
                  BoxHomeButton(
                    label: 'Usar foto de ejemplo',
                    small: true,
                    onPressed: (_atLimit || _compressing)
                        ? null
                        : _addSamplePhoto,
                  ),
                ],
              ),
              if (widget.allowMultiple) ...[
                const SizedBox(height: 8),
                const Text(
                  'Podés adjuntar varias fotos. En la vista predeterminada de la caja se muestra solo la primera.',
                  style: TextStyle(
                    fontSize: 12,
                    color: BoxHomeTokens.slate500,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Abre el modal de galería fotográfica bajo demanda (`openPhotoModal` en
/// `prototipo/js/app.js`) con navegación entre fotos, tira de miniaturas y
/// apertura a pantalla completa.
Future<void> showPhotoGalleryModal(
  BuildContext context,
  BoxHomeController controller, {
  required List<String> photoIds,
  int initialIndex = 0,
  String? entityTitle,
}) async {
  final validIds = photoIds
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList(growable: false);
  if (validIds.isEmpty) {
    controller.showToast('Foto no disponible.', isError: true);
    return;
  }

  await showDialog<void>(
    context: context,
    builder: (_) => _PhotoGalleryDialog(
      controller: controller,
      photoIds: validIds,
      initialIndex: initialIndex.clamp(0, validIds.length - 1),
      entityTitle: entityTitle,
    ),
  );
}

class _PhotoGalleryDialog extends StatefulWidget {
  const _PhotoGalleryDialog({
    required this.controller,
    required this.photoIds,
    required this.initialIndex,
    this.entityTitle,
  });

  final BoxHomeController controller;
  final List<String> photoIds;
  final int initialIndex;
  final String? entityTitle;

  @override
  State<_PhotoGalleryDialog> createState() => _PhotoGalleryDialogState();
}

class _PhotoGalleryDialogState extends State<_PhotoGalleryDialog> {
  late int _index;
  final Map<String, CachedPhotoAsset> _loadedAssets = {};
  bool _loading = false;
  String? _errorMsg;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _loadCurrent();
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  String get _currentId => widget.photoIds[_index];

  Future<void> _loadCurrent() async {
    final fid = _currentId;
    if (_loadedAssets.containsKey(fid)) {
      setState(() => _errorMsg = null);
      return;
    }
    setState(() {
      _loading = true;
      _errorMsg = null;
    });
    final asset = await widget.controller.loadPhotoOnDemand(fid);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (asset != null) {
        _loadedAssets[fid] = asset;
      } else {
        _errorMsg = 'No se pudo descargar la fotografía ($fid).';
      }
    });
  }

  void _step(int delta) {
    final total = widget.photoIds.length;
    if (total <= 1) return;
    setState(() {
      _index = ((_index + delta) % total + total) % total;
    });
    _loadCurrent();
  }

  void _selectIndex(int nextIdx) {
    if (nextIdx < 0 || nextIdx >= widget.photoIds.length) return;
    setState(() => _index = nextIdx);
    _loadCurrent();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.photoIds.length;
    final titleText = total > 1 ? 'Fotos (${_index + 1} de $total)' : 'Foto';
    final currentAsset = _loadedAssets[_currentId];

    return KeyboardListener(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: (ev) {
        if (ev is! KeyDownEvent) return;
        if (ev.logicalKey == LogicalKeyboardKey.arrowRight) _step(1);
        if (ev.logicalKey == LogicalKeyboardKey.arrowLeft) _step(-1);
      },
      child: Dialog(
        insetPadding: const EdgeInsets.all(16),
        backgroundColor: BoxHomeTokens.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(BoxHomeTokens.radiusXl),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 560,
            maxHeight: MediaQuery.sizeOf(context).height * 0.9,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        titleText,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => Navigator.of(context).pop(),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: BoxHomeTokens.slate200),
                        ),
                        child: const Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: BoxHomeTokens.slate700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Marco principal (.photo-modal__frame)
                Container(
                  constraints: const BoxConstraints(
                    minHeight: 220,
                    maxHeight: 360,
                  ),
                  decoration: BoxDecoration(
                    color: BoxHomeTokens.slate50,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: BoxHomeTokens.slate200),
                  ),
                  clipBehavior: Clip.antiAlias,
                  alignment: Alignment.center,
                  child: _loading
                      ? const Padding(
                          padding: EdgeInsets.all(40),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircularProgressIndicator(
                                color: BoxHomeTokens.amber600,
                              ),
                              SizedBox(height: 12),
                              Text(
                                'Descargando foto bajo demanda...',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: BoxHomeTokens.slate500,
                                ),
                              ),
                            ],
                          ),
                        )
                      : (_errorMsg != null
                            ? Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  _errorMsg!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: BoxHomeTokens.red600,
                                  ),
                                ),
                              )
                            : (currentAsset != null
                                  ? Image.memory(
                                      currentAsset.bytes,
                                      fit: BoxFit.contain,
                                      gaplessPlayback: true,
                                    )
                                  : const SizedBox.shrink())),
                ),
                const SizedBox(height: 12),

                // Fila de metadatos y navegación (.photo-modal__meta-row)
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (widget.entityTitle != null &&
                            widget.entityTitle!.trim().isNotEmpty)
                          Text(
                            widget.entityTitle!,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: BoxHomeTokens.slate800,
                            ),
                          ),
                        Text(
                          currentAsset != null
                              ? '${currentAsset.sizeKb} KB · ${currentAsset.loadedFromCache ? 'En caché local' : 'Descargada bajo demanda'}'
                              : _currentId,
                          style: const TextStyle(
                            fontSize: 12,
                            color: BoxHomeTokens.slate500,
                          ),
                        ),
                      ],
                    ),
                    if (total > 1)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          BoxHomeButton(
                            label: '← Anterior',
                            small: true,
                            onPressed: () => _step(-1),
                          ),
                          const SizedBox(width: 6),
                          BoxHomeButton(
                            label: 'Siguiente →',
                            small: true,
                            onPressed: () => _step(1),
                          ),
                        ],
                      ),
                  ],
                ),

                // Tira de miniaturas (.photo-modal__thumbs)
                if (total > 1) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 54,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: total,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, idx) {
                        final fid = widget.photoIds[idx];
                        final active = idx == _index;
                        final cached =
                            _loadedAssets[fid]?.file ??
                            widget.controller.getCachedPhotoSync(fid);
                        return InkWell(
                          onTap: () => _selectIndex(idx),
                          borderRadius: BorderRadius.circular(9),
                          child: Container(
                            width: 64,
                            height: 50,
                            decoration: BoxDecoration(
                              color: BoxHomeTokens.slate50,
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(
                                color: active
                                    ? BoxHomeTokens.amber600
                                    : BoxHomeTokens.slate200,
                                width: 2,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: cached != null
                                ? Image.file(cached, fit: BoxFit.cover)
                                : Center(
                                    child: Text(
                                      '#${idx + 1}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: BoxHomeTokens.slate500,
                                      ),
                                    ),
                                  ),
                          ),
                        );
                      },
                    ),
                  ),
                ],

                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    BoxHomeButton(
                      label: 'Pantalla completa',
                      leadingIcon: Icons.open_in_full_rounded,
                      onPressed: currentAsset == null
                          ? null
                          : () => showPhotoFullscreenLightbox(
                              context,
                              widget.controller,
                              photoIds: widget.photoIds,
                              initialIndex: _index,
                              caption: widget.entityTitle,
                            ),
                    ),
                    BoxHomeButton(
                      label: 'Cerrar',
                      variant: BoxHomeButtonVariant.dark,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Visor de foto a pantalla completa (`#photo-lightbox` en `prototipo/`)
/// con soporte de zoom interactivo y navegación entre imágenes.
Future<void> showPhotoFullscreenLightbox(
  BuildContext context,
  BoxHomeController controller, {
  required List<String> photoIds,
  int initialIndex = 0,
  String? caption,
}) async {
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Cerrar pantalla completa',
    barrierColor: const Color(0xF0020617),
    pageBuilder: (ctx, _, _) => _FullscreenPhotoLightbox(
      controller: controller,
      photoIds: photoIds,
      initialIndex: initialIndex,
      caption: caption,
    ),
  );
}

class _FullscreenPhotoLightbox extends StatefulWidget {
  const _FullscreenPhotoLightbox({
    required this.controller,
    required this.photoIds,
    required this.initialIndex,
    this.caption,
  });

  final BoxHomeController controller;
  final List<String> photoIds;
  final int initialIndex;
  final String? caption;

  @override
  State<_FullscreenPhotoLightbox> createState() =>
      _FullscreenPhotoLightboxState();
}

class _FullscreenPhotoLightboxState extends State<_FullscreenPhotoLightbox> {
  late int _index;
  CachedPhotoAsset? _asset;
  bool _loading = true;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.photoIds.length - 1);
    _load();
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final loaded = await widget.controller.loadPhotoOnDemand(
      widget.photoIds[_index],
    );
    if (!mounted) return;
    setState(() {
      _asset = loaded;
      _loading = false;
    });
  }

  void _step(int delta) {
    final total = widget.photoIds.length;
    if (total <= 1) return;
    setState(() {
      _index = ((_index + delta) % total + total) % total;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.photoIds.length;
    final prefix = total > 1 ? 'Foto ${_index + 1} de $total · ' : '';
    final title = '$prefix${widget.caption ?? widget.photoIds[_index]}';

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: KeyboardListener(
          focusNode: _focusNode,
          autofocus: true,
          onKeyEvent: (ev) {
            if (ev is! KeyDownEvent) return;
            if (ev.logicalKey == LogicalKeyboardKey.arrowRight) _step(1);
            if (ev.logicalKey == LogicalKeyboardKey.arrowLeft) _step(-1);
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
                decoration: const BoxDecoration(
                  color: Color(0xD90F172A),
                  border: Border(
                    bottom: BorderSide(color: Color(0x3394A3B8)),
                  ),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: BoxHomeTokens.slate50,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (total > 1) ...[
                          BoxHomeButton(
                            label: '←',
                            small: true,
                            onPressed: () => _step(-1),
                          ),
                          const SizedBox(width: 8),
                          BoxHomeButton(
                            label: '→',
                            small: true,
                            onPressed: () => _step(1),
                          ),
                          const SizedBox(width: 8),
                        ],
                        BoxHomeButton(
                          label: 'Salir de pantalla completa ✕',
                          small: true,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(context).pop(),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: _loading
                          ? const CircularProgressIndicator(
                              color: BoxHomeTokens.amber500,
                            )
                          : (_asset != null
                                ? GestureDetector(
                                    onTap: () {},
                                    child: InteractiveViewer(
                                      minScale: 0.8,
                                      maxScale: 4.0,
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child: Image.memory(
                                          _asset!.bytes,
                                          fit: BoxFit.contain,
                                        ),
                                      ),
                                    ),
                                  )
                                : const Text(
                                    'Foto no disponible.',
                                    style: TextStyle(color: Colors.white),
                                  )),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
