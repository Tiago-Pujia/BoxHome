import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/boxhome_tokens.dart';
import '../../data/drive/drive_api_client.dart';
import '../../data/drive/drive_credentials_store.dart';
import '../../data/local/boxhome_database.dart';
import '../../data/models/inventory_models.dart';
import '../../data/photos/photo_cache_and_sync_service.dart';
import '../../state/boxhome_controller.dart';
import '../widgets/boxhome_primitives.dart';
import '../widgets/browser_ux_widgets.dart';
import '../widgets/photo_widgets.dart';

class _BoxHomeModalShell extends StatelessWidget {
  const _BoxHomeModalShell({
    required this.title,
    this.subtitle,
    required this.child,
    this.maxWidth = 520,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      backgroundColor: BoxHomeTokens.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(BoxHomeTokens.radiusXl),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxWidth,
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: BoxHomeTokens.slate900,
                          ),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: BoxHomeTokens.slate500,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  InkWell(
                    onTap: () => Navigator.of(context).maybePop(),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: BoxHomeTokens.slate200),
                      ),
                      child: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: BoxHomeTokens.slate700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

Widget _fieldLabel(String text) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: BoxHomeTokens.slate700,
      ),
    ),
  );
}

bool _sameDraftPhotos(List<DraftPhotoItem> current, List<String> initialIds) {
  if (current.length != initialIds.length) return false;
  for (var i = 0; i < current.length; i++) {
    if (!current[i].isExisting || current[i].fileId != initialIds[i]) {
      return false;
    }
  }
  return true;
}

class _GuardedFormModalScope extends StatefulWidget {
  const _GuardedFormModalScope({
    required this.controller,
    required this.formId,
    required this.isDirty,
    required this.builder,
  });

  final BoxHomeController controller;
  final String formId;
  final bool Function() isDirty;
  final Widget Function(BuildContext context, VoidCallback closeForSubmit)
  builder;

  @override
  State<_GuardedFormModalScope> createState() => _GuardedFormModalScopeState();
}

class _GuardedFormModalScopeState extends State<_GuardedFormModalScope> {
  bool _submittingOrConfirmed = false;
  bool _prompting = false;

  @override
  void initState() {
    super.initState();
    widget.controller.dirtyRegistry.register(
      widget.formId,
      () => !_submittingOrConfirmed && widget.isDirty(),
    );
  }

  @override
  void dispose() {
    widget.controller.dirtyRegistry.unregister(widget.formId);
    super.dispose();
  }

  void _closeForSubmit() {
    _submittingOrConfirmed = true;
    widget.controller.dirtyRegistry.unregister(widget.formId);
    Navigator.of(context).pop();
  }

  Future<void> _onAttemptClose() async {
    if (_submittingOrConfirmed || !widget.isDirty()) {
      _submittingOrConfirmed = true;
      if (mounted) Navigator.of(context).pop();
      return;
    }
    if (_prompting) return;
    _prompting = true;
    try {
      final discard = await showDiscardUnsavedChangesDialog(context);
      if (discard && mounted) {
        _submittingOrConfirmed = true;
        widget.controller.dirtyRegistry.unregister(widget.formId);
        Navigator.of(context).pop();
      }
    } finally {
      _prompting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<void>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _onAttemptClose();
      },
      child: widget.builder(context, _closeForSubmit),
    );
  }
}

Future<void> showAlmacenModal(
  BuildContext context,
  BoxHomeController controller, {
  AlmacenRecord? existing,
}) async {
  final initUbic = existing?.ubicacion ?? '';
  final initDesc = existing?.descripcion ?? '';
  final initFotos = List<String>.from(existing?.fotos ?? const <String>[]);
  final ubicCtrl = TextEditingController(text: initUbic);
  final descCtrl = TextEditingController(text: initDesc);
  var draftPhotos = <DraftPhotoItem>[
    for (final fid in initFotos) DraftPhotoItem.existing(fileId: fid),
  ];

  await showDialog<void>(
    context: context,
    builder: (ctx) => _GuardedFormModalScope(
      controller: controller,
      formId: 'almacen_${existing?.idAlmacen ?? 'new'}',
      isDirty: () =>
          ubicCtrl.text != initUbic ||
          descCtrl.text != initDesc ||
          !_sameDraftPhotos(draftPhotos, initFotos),
      builder: (ctx, closeForSubmit) => StatefulBuilder(
        builder: (ctx, setModalState) => _BoxHomeModalShell(
          title: existing != null
              ? 'Editar Almacén #${existing.idAlmacen}'
              : 'Nuevo Almacén',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _fieldLabel('Ubicación *'),
              TextField(
                controller: ubicCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Ej: Galpón - Piso de arriba',
                ),
              ),
              const SizedBox(height: 12),
              _fieldLabel('Descripción'),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  hintText: 'Estantería o referencia visual...',
                ),
              ),
              const SizedBox(height: 12),
              ModalPhotoPickerField(
                controller: controller,
                label: 'Foto del espacio (opcional)',
                items: draftPhotos,
                onChanged: (next) => setModalState(() => draftPhotos = next),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  BoxHomeButton(
                    label: 'Cancelar',
                    onPressed: () => Navigator.of(ctx).maybePop(),
                  ),
                  const SizedBox(width: 8),
                  BoxHomeButton(
                    label: 'Guardar',
                    variant: BoxHomeButtonVariant.primary,
                    onPressed: () async {
                      final ubic = ubicCtrl.text.trim();
                      if (ubic.isEmpty) return;
                      closeForSubmit();
                      await controller.saveAlmacen(
                        idAlmacen: existing?.idAlmacen,
                        ubicacion: ubic,
                        descripcion: descCtrl.text,
                        draftPhotos: draftPhotos,
                      );
                    },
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

Future<void> showCajaModal(
  BuildContext context,
  BoxHomeController controller, {
  CajaRecord? existing,
  int? defaultAlmacenId,
}) async {
  final almacenes = controller.activeAlmacenes;
  if (almacenes.isEmpty) {
    controller.showToast(
      'Creá primero un almacén activo para guardar la caja.',
      isError: true,
    );
    return;
  }

  var selectedAlmId =
      existing?.idAlmacen ?? defaultAlmacenId ?? almacenes.first.idAlmacen;
  if (!almacenes.any((a) => a.idAlmacen == selectedAlmId)) {
    selectedAlmId = almacenes.first.idAlmacen;
  }

  final initAlmId = selectedAlmId;
  final initNombre = existing?.nombre ?? '';
  final initDesc = existing?.descripcion ?? '';
  final initFotos = List<String>.from(existing?.fotos ?? const <String>[]);
  final nombreCtrl = TextEditingController(text: initNombre);
  final descCtrl = TextEditingController(text: initDesc);
  var draftPhotos = <DraftPhotoItem>[
    for (final fid in initFotos) DraftPhotoItem.existing(fileId: fid),
  ];

  await showDialog<void>(
    context: context,
    builder: (ctx) => _GuardedFormModalScope(
      controller: controller,
      formId: 'caja_${existing?.idCaja ?? 'new'}',
      isDirty: () =>
          selectedAlmId != initAlmId ||
          nombreCtrl.text != initNombre ||
          descCtrl.text != initDesc ||
          !_sameDraftPhotos(draftPhotos, initFotos),
      builder: (ctx, closeForSubmit) => StatefulBuilder(
        builder: (ctx, setModalState) => _BoxHomeModalShell(
          title: existing != null
              ? 'Editar / Reubicar Caja #${existing.idCaja}'
              : 'Nueva Caja',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _fieldLabel('Almacén *'),
              DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: selectedAlmId,
                items: [
                  for (final a in almacenes)
                    DropdownMenuItem(
                      value: a.idAlmacen,
                      child: Text(
                        a.ubicacion,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (val) {
                  if (val != null) setModalState(() => selectedAlmId = val);
                },
              ),
              const SizedBox(height: 12),
              _fieldLabel('Nombre de la caja *'),
              TextField(
                controller: nombreCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Ej: Cosas de Navidad',
                ),
              ),
              const SizedBox(height: 12),
              _fieldLabel('Descripción'),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  hintText: 'Color, tapa, tamaño...',
                ),
              ),
              const SizedBox(height: 12),
              ModalPhotoPickerField(
                controller: controller,
                label: 'Foto de la caja (opcional)',
                items: draftPhotos,
                onChanged: (next) => setModalState(() => draftPhotos = next),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  BoxHomeButton(
                    label: 'Cancelar',
                    onPressed: () => Navigator.of(ctx).maybePop(),
                  ),
                  const SizedBox(width: 8),
                  BoxHomeButton(
                    label: 'Guardar',
                    variant: BoxHomeButtonVariant.primary,
                    onPressed: () async {
                      final nombre = nombreCtrl.text.trim();
                      if (nombre.isEmpty) return;
                      closeForSubmit();
                      await controller.saveCaja(
                        idCaja: existing?.idCaja,
                        idAlmacen: selectedAlmId,
                        nombre: nombre,
                        descripcion: descCtrl.text,
                        draftPhotos: draftPhotos,
                      );
                    },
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

Future<void> showCatalogoModal(
  BuildContext context,
  BoxHomeController controller, {
  CatalogoRecord? existing,
}) async {
  final initNombre = existing?.nombre ?? '';
  final initDesc = existing?.descripcion ?? '';
  final nombreCtrl = TextEditingController(text: initNombre);
  final descCtrl = TextEditingController(text: initDesc);

  await showDialog<void>(
    context: context,
    builder: (ctx) => _GuardedFormModalScope(
      controller: controller,
      formId: 'catalogo_${existing?.idCatalogo ?? 'new'}',
      isDirty: () =>
          nombreCtrl.text != initNombre || descCtrl.text != initDesc,
      builder: (ctx, closeForSubmit) => _BoxHomeModalShell(
        title: existing != null
            ? 'Editar artículo del catálogo'
            : 'Nuevo artículo reutilizable',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _fieldLabel('Nombre base *'),
            TextField(
              controller: nombreCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Ej: Pilas AA recargables',
              ),
            ),
            const SizedBox(height: 12),
            _fieldLabel('Descripción general (opcional)'),
            TextField(
              controller: descCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                hintText: 'Modelo, voltaje, medida estándar...',
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                BoxHomeButton(
                  label: 'Cancelar',
                  onPressed: () => Navigator.of(ctx).maybePop(),
                ),
                const SizedBox(width: 8),
                BoxHomeButton(
                  label: 'Guardar',
                  variant: BoxHomeButtonVariant.primary,
                  onPressed: () async {
                    final nombre = nombreCtrl.text.trim();
                    if (nombre.isEmpty) return;
                    closeForSubmit();
                    await controller.saveCatalogo(
                      idCatalogo: existing?.idCatalogo,
                      nombre: nombre,
                      descripcion: descCtrl.text,
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> showCatalogDetailModal(
  BuildContext context,
  BoxHomeController controller,
  CatalogoRecord cat,
) async {
  final usage =
      controller.db?.getCatalogoUsage(cat.idCatalogo) ??
      const CatalogUsageSummary(
        itemsCount: 0,
        totalUnits: 0,
        hasCountedItems: false,
        boxes: [],
      );

  await showDialog<void>(
    context: context,
    builder: (ctx) => _BoxHomeModalShell(
      title: cat.nombre,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              const BoxHomePill(
                text: 'Catálogo reutilizable',
                tone: BoxHomePillTone.sky,
              ),
              BoxHomePill(
                text: usage.formatLabel(),
                tone: BoxHomePillTone.id,
              ),
            ],
          ),
          if ((cat.descripcion ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              cat.descripcion!,
              style: TextStyle(
                fontSize: 12.5,
                color: BoxHomeTokens.slate500,
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (usage.boxes.isEmpty)
            Text(
              'Actualmente no hay cajas activas vinculadas a este artículo.',
              style: TextStyle(fontSize: 12.5, color: BoxHomeTokens.slate500),
            )
          else ...[
            const Text(
              'Ubicaciones en tu inventario:',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            for (final m in usage.boxes)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: BoxHomeTokens.surface,
                  borderRadius: BorderRadius.circular(BoxHomeTokens.radiusMd),
                  border: Border.all(color: BoxHomeTokens.slate200),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              BoxHomePill(
                                text: '#${m.caja.idCaja}',
                                tone: BoxHomePillTone.id,
                              ),
                              Text(
                                m.caja.nombre,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                m.item.mostrarCantidad
                                    ? '· ${m.item.cantidad} unid.'
                                    : '· Registrado',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: BoxHomeTokens.slate600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            m.almacen.ubicacion,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: BoxHomeTokens.slate500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    BoxHomeButton(
                      label: 'Abrir caja →',
                      small: true,
                      variant: BoxHomeButtonVariant.dark,
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        controller.navigate(
                          BoxHomeView.cajaDetail,
                          idCaja: m.caja.idCaja,
                        );
                      },
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              BoxHomeButton(
                label: 'Editar catálogo',
                onPressed: () {
                  Navigator.of(ctx).pop();
                  showCatalogoModal(context, controller, existing: cat);
                },
              ),
              const SizedBox(width: 8),
              BoxHomeButton(
                label: 'Cerrar',
                variant: BoxHomeButtonVariant.dark,
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

Future<void> showItemModal(
  BuildContext context,
  BoxHomeController controller, {
  required int idCaja,
  ProductoXCajaRecord? existing,
}) async {
  final initNombre = existing?.nombre ?? '';
  final initQty = (existing != null && existing.mostrarCantidad)
      ? '${existing.cantidad}'
      : '';
  final initDesc = existing?.descripcion ?? '';
  final initCatId = existing?.idCatalogo;
  final initFotos = List<String>.from(existing?.fotos ?? const <String>[]);

  final nameCtrl = TextEditingController(text: initNombre);
  final qtyCtrl = TextEditingController(text: initQty);
  final descCtrl = TextEditingController(text: initDesc);
  var linkedCatalogId = initCatId;
  var browseCatalog = false;
  var saveToCatalog = false;
  var draftPhotos = <DraftPhotoItem>[
    for (final fid in initFotos) DraftPhotoItem.existing(fileId: fid),
  ];

  await showDialog<void>(
    context: context,
    builder: (ctx) => _GuardedFormModalScope(
      controller: controller,
      formId: 'item_${existing?.idProductoXCaja ?? 'new'}',
      isDirty: () =>
          nameCtrl.text != initNombre ||
          qtyCtrl.text != initQty ||
          descCtrl.text != initDesc ||
          linkedCatalogId != initCatId ||
          saveToCatalog ||
          !_sameDraftPhotos(draftPhotos, initFotos),
      builder: (ctx, closeForSubmit) => StatefulBuilder(
        builder: (ctx, setModalState) {
        final allCatalog = controller.activeCatalogo;
        final linkedCat = linkedCatalogId != null
            ? controller.db?.getCatalogoById(linkedCatalogId!)
            : null;
        final suggestions = linkedCat == null &&
                (browseCatalog || nameCtrl.text.trim().isNotEmpty)
            ? (browseCatalog && nameCtrl.text.trim().isEmpty
                ? allCatalog
                : (controller.db?.searchCatalogo(nameCtrl.text) ?? const []))
            : const <CatalogoRecord>[];

        return _BoxHomeModalShell(
          title: existing != null
              ? 'Editar Producto'
              : 'Agregar Producto a Caja #$idCaja',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Nombre del producto *',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: BoxHomeTokens.slate700,
                    ),
                  ),
                  if (allCatalog.isNotEmpty && linkedCat == null)
                    InkWell(
                      onTap: () =>
                          setModalState(() => browseCatalog = !browseCatalog),
                      child: Text(
                        browseCatalog
                            ? 'Ocultar catálogo'
                            : 'Elegir del catálogo (${allCatalog.length})',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: BoxHomeTokens.amber700,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 5),
              TextField(
                controller: nameCtrl,
                autofocus: true,
                onChanged: (_) => setModalState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Ej: Árbol de Navidad, Cable HDMI, Pilas AA...',
                ),
              ),
              if (linkedCat != null && linkedCat.isActive) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: BoxHomeTokens.sky50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: BoxHomeTokens.sky200),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Vinculado al catálogo: ${linkedCat.nombre}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: BoxHomeTokens.slate800,
                          ),
                        ),
                      ),
                      BoxHomeButton(
                        label: 'Desvincular',
                        small: true,
                        onPressed: () =>
                            setModalState(() => linkedCatalogId = null),
                      ),
                    ],
                  ),
                ),
              ] else if (suggestions.isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  constraints: const BoxConstraints(maxHeight: 170),
                  decoration: BoxDecoration(
                    color: BoxHomeTokens.slate50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: BoxHomeTokens.slate200),
                  ),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final c in suggestions.take(6))
                        InkWell(
                          onTap: () {
                            setModalState(() {
                              linkedCatalogId = c.idCatalogo;
                              nameCtrl.text = c.nombre;
                              if (descCtrl.text.trim().isEmpty &&
                                  (c.descripcion ?? '').isNotEmpty) {
                                descCtrl.text = c.descripcion!;
                              }
                              browseCatalog = false;
                            });
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            child: Text(
                              c.nombre,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              _fieldLabel('Cantidad'),
              TextField(
                controller: qtyCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  hintText: 'Opcional (ej: 3 unidades)',
                ),
              ),
              const SizedBox(height: 12),
              _fieldLabel('Notas o detalles en esta caja'),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  hintText: 'Medidas, estado, color...',
                ),
              ),
              const SizedBox(height: 12),
              ModalPhotoPickerField(
                controller: controller,
                label: 'Fotos del producto (opcional)',
                items: draftPhotos,
                allowMultiple: true,
                onChanged: (next) => setModalState(() => draftPhotos = next),
              ),
              if (linkedCat == null) ...[
                const SizedBox(height: 12),
                InkWell(
                  onTap: () =>
                      setModalState(() => saveToCatalog = !saveToCatalog),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: BoxHomeTokens.slate50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: BoxHomeTokens.slate200),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Checkbox(
                          value: saveToCatalog,
                          onChanged: (v) => setModalState(
                            () => saveToCatalog = v ?? false,
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Guardar en el catálogo reutilizable',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                'Opcional: para cosas que repetís en varias cajas y querés ver su total.',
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
              ],
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  BoxHomeButton(
                    label: 'Cancelar',
                    onPressed: () => Navigator.of(ctx).maybePop(),
                  ),
                  const SizedBox(width: 8),
                  BoxHomeButton(
                    label: 'Guardar',
                    variant: BoxHomeButtonVariant.primary,
                    onPressed: () async {
                      final nombre = nameCtrl.text.trim();
                      if (nombre.isEmpty) return;
                      final rawQty = qtyCtrl.text.trim();
                      final showQty = rawQty.isNotEmpty;
                      final parsedQty = showQty
                          ? (int.tryParse(rawQty) ?? 1).clamp(0, 999999)
                          : 1;
                      closeForSubmit();
                      await controller.saveItem(
                        idProductoXCaja: existing?.idProductoXCaja,
                        idCaja: idCaja,
                        nombre: nombre,
                        descripcion: descCtrl.text,
                        mostrarCantidad: showQty,
                        cantidad: parsedQty,
                        idCatalogo: linkedCatalogId,
                        saveToCatalog: saveToCatalog,
                        draftPhotos: draftPhotos,
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        );
      },
      ),
    ),
  );
}

Future<void> showMoveItemModal(
  BuildContext context,
  BoxHomeController controller,
  ProductoXCajaRecord item,
) async {
  final candidates = controller.activeCajas
      .where((c) => c.idCaja != item.idCaja)
      .toList(growable: false);
  if (candidates.isEmpty) {
    controller.showToast(
      'Creá otra caja activa primero para poder mover este producto.',
      isError: true,
    );
    return;
  }

  int? filterAlm;
  var filterQuery = '';
  final initSelectedCajaId = candidates.first.idCaja;
  int? selectedCajaId = initSelectedCajaId;
  final askQty = item.mostrarCantidad && item.cantidad > 1;
  final initQtyText = '${item.cantidad}';
  final qtyCtrl = TextEditingController(text: initQtyText);

  await showDialog<void>(
    context: context,
    builder: (ctx) => _GuardedFormModalScope(
      controller: controller,
      formId: 'move_${item.idProductoXCaja}',
      isDirty: () =>
          selectedCajaId != initSelectedCajaId ||
          (askQty && qtyCtrl.text != initQtyText),
      builder: (ctx, closeForSubmit) => StatefulBuilder(
        builder: (ctx, setModalState) {
        final q = stripDiacritics(filterQuery);
        final filtered = candidates.where((b) {
          if (filterAlm != null && b.idAlmacen != filterAlm) return false;
          if (q.isEmpty) return true;
          final alm = controller.db?.getAlmacenById(b.idAlmacen);
          return stripDiacritics(b.nombre).contains(q) ||
              (alm != null && stripDiacritics(alm.ubicacion).contains(q)) ||
              '#${b.idCaja}'.contains(q) ||
              '${b.idCaja}'.contains(q.replaceFirst('#', ''));
        }).toList(growable: false);

        if (!filtered.any((b) => b.idCaja == selectedCajaId)) {
          selectedCajaId = filtered.isNotEmpty ? filtered.first.idCaja : null;
        }

        return _BoxHomeModalShell(
          title: askQty
              ? 'Mover unidades a otra caja'
              : 'Mover producto a otra caja',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _fieldLabel('Producto'),
              TextField(
                enabled: false,
                controller: TextEditingController(
                  text: item.mostrarCantidad
                      ? '${item.nombre} (actual: ${item.cantidad} unid.)'
                      : item.nombre,
                ),
              ),
              const SizedBox(height: 12),
              _fieldLabel('Filtrar caja destino'),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int?>(
                      isExpanded: true,
                      initialValue: filterAlm,
                      items: [
                        const DropdownMenuItem(
                          value: null,
                          child: Text('Todos los almacenes'),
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
                      onChanged: (v) => setModalState(() => filterAlm = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      onChanged: (v) => setModalState(() => filterQuery = v),
                      decoration: const InputDecoration(
                        hintText: '#ID o nombre...',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _fieldLabel('Caja destino *'),
              Container(
                constraints: const BoxConstraints(maxHeight: 196),
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: BoxHomeTokens.slate50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: BoxHomeTokens.slate200),
                ),
                child: filtered.isEmpty
                    ? Padding(
                        padding: EdgeInsets.all(14),
                        child: Text(
                          'No hay cajas destino que coincidan con ese filtro.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: BoxHomeTokens.slate500,
                          ),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (ctx, idx) {
                          final b = filtered[idx];
                          final alm = controller.db?.getAlmacenById(b.idAlmacen);
                          final isSelected = b.idCaja == selectedCajaId;
                          return InkWell(
                            onTap: () => setModalState(
                              () => selectedCajaId = b.idCaja,
                            ),
                            borderRadius: BorderRadius.circular(9),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? BoxHomeTokens.amber50
                                    : BoxHomeTokens.surface,
                                borderRadius: BorderRadius.circular(9),
                                border: Border.all(
                                  color: isSelected
                                      ? BoxHomeTokens.amber600
                                      : BoxHomeTokens.slate200,
                                ),
                              ),
                              child: Row(
                                children: [
                                  BoxHomePill(
                                    text: '#${b.idCaja}',
                                    tone: BoxHomePillTone.id,
                                  ),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          b.nombre,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                        if (alm != null)
                                          Text(
                                            alm.ubicacion,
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
                                  if (isSelected)
                                    Text(
                                      '✓',
                                      style: TextStyle(
                                        color: BoxHomeTokens.amber700,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
              if (askQty) ...[
                const SizedBox(height: 12),
                _fieldLabel('Cantidad a mover (1–${item.cantidad}) *'),
                TextField(
                  controller: qtyCtrl,
                  keyboardType: TextInputType.number,
                ),
              ],
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  BoxHomeButton(
                    label: 'Cancelar',
                    onPressed: () => Navigator.of(ctx).maybePop(),
                  ),
                  const SizedBox(width: 8),
                  BoxHomeButton(
                    label: askQty ? 'Mover unidades' : 'Mover producto',
                    variant: BoxHomeButtonVariant.primary,
                    onPressed: selectedCajaId == null
                        ? null
                        : () async {
                            final qty = askQty
                                ? (int.tryParse(qtyCtrl.text.trim()) ??
                                      item.cantidad)
                                : 1;
                            final target = selectedCajaId!;
                            closeForSubmit();
                            await controller.moveItem(
                              idProductoXCaja: item.idProductoXCaja,
                              targetCajaId: target,
                              qty: qty,
                            );
                          },
                  ),
                ],
              ),
            ],
          ),
        );
      },
      ),
    ),
  );
}

Future<void> showConfirmPurgeModal(
  BuildContext context,
  BoxHomeController controller, {
  required String kind,
  required int id,
  required String title,
  required int photoCount,
}) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => _BoxHomeModalShell(
      title: 'Eliminar definitivamente',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '¿Confirmás eliminar definitivamente "$title"?',
            style: TextStyle(fontSize: 14, color: BoxHomeTokens.slate800),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: BoxHomeTokens.red50,
              borderRadius: BorderRadius.circular(BoxHomeTokens.radiusMd),
              border: Border.all(color: BoxHomeTokens.red300),
            ),
            child: Text(
              photoCount > 0
                  ? 'Esta acción no se puede deshacer: eliminará el elemento y sus $photoCount foto(s) asociadas en Google Drive.'
                  : 'Esta acción no se puede deshacer: eliminará permanentemente el registro.',
              style: TextStyle(
                fontSize: 12.5,
                color: BoxHomeTokens.red700,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              BoxHomeButton(
                label: 'Cancelar',
                onPressed: () => Navigator.of(ctx).pop(),
              ),
              const SizedBox(width: 8),
              BoxHomeButton(
                label: 'Sí, eliminar definitivamente',
                variant: BoxHomeButtonVariant.danger,
                onPressed: () async {
                  Navigator.of(ctx).pop();
                  await controller.purgeEntity(kind, id);
                },
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

Future<void> showConfirmPurgeAllModal(
  BuildContext context,
  BoxHomeController controller, {
  required String filterKind,
  required int itemCount,
  required int photoCount,
}) async {
  final scopeTxt = switch (filterKind) {
    'almacen' => 'todos los almacenes en papelera',
    'caja' => 'todas las cajas en papelera',
    'producto' => 'todos los productos en papelera',
    'catalogo' => 'todos los artículos del catálogo en papelera',
    _ => 'toda la papelera',
  };

  await showDialog<void>(
    context: context,
    builder: (ctx) => _BoxHomeModalShell(
      title: 'Eliminar todo definitivamente',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '¿Confirmás vaciar $scopeTxt ($itemCount ${itemCount == 1 ? 'elemento' : 'elementos'})?',
            style: TextStyle(fontSize: 14, color: BoxHomeTokens.slate800),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: BoxHomeTokens.red50,
              borderRadius: BorderRadius.circular(BoxHomeTokens.radiusMd),
              border: Border.all(color: BoxHomeTokens.red300),
            ),
            child: Text(
              photoCount > 0
                  ? 'Esta acción no se puede deshacer: eliminará permanentemente los registros y sus $photoCount foto(s) asociadas en Google Drive.'
                  : 'Esta acción no se puede deshacer: eliminará permanentemente los registros seleccionados.',
              style: TextStyle(
                fontSize: 12.5,
                color: BoxHomeTokens.red700,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              BoxHomeButton(
                label: 'Cancelar',
                onPressed: () => Navigator.of(ctx).pop(),
              ),
              const SizedBox(width: 8),
              BoxHomeButton(
                label: 'Sí, eliminar todo',
                variant: BoxHomeButtonVariant.danger,
                onPressed: () async {
                  Navigator.of(ctx).pop();
                  await controller.purgeAllArchived(filterKind);
                },
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

Future<void> showOAuthCredentialsModal(
  BuildContext context,
  BoxHomeController controller,
) async {
  final current = controller.oauthConfig;
  final desktopIdCtrl = TextEditingController(text: current.desktopClientId);
  final desktopSecretCtrl = TextEditingController(
    text: current.desktopClientSecret,
  );
  final androidIdCtrl = TextEditingController(text: current.androidClientId);
  final webIdCtrl = TextEditingController(text: current.webClientId);
  final pickerKeyCtrl = TextEditingController(text: current.pickerApiKey);
  final pickerAppCtrl = TextEditingController(text: current.pickerAppId);

  String? importFeedback;
  bool importFeedbackIsError = false;
  bool importingJson = false;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) {
        Future<void> handleImportJson() async {
          if (importingJson) return;
          setModalState(() {
            importingJson = true;
            importFeedback = null;
            importFeedbackIsError = false;
          });
          try {
            final picked = await FilePicker.pickFile(
              dialogTitle:
                  'Seleccionar archivo client_secret_*.json de Google Cloud Console',
              type: FileType.custom,
              allowedExtensions: const ['json'],
            );
            if (picked == null) {
              setModalState(() => importingJson = false);
              return;
            }
            final bytes = await picked.readAsBytes();
            final rawText = utf8.decode(bytes);
            final currentFormConfig = OAuthClientConfig(
              desktopClientId: desktopIdCtrl.text.trim(),
              desktopClientSecret: desktopSecretCtrl.text.trim(),
              androidClientId: androidIdCtrl.text.trim(),
              webClientId: webIdCtrl.text.trim(),
              pickerApiKey: pickerKeyCtrl.text.trim(),
              pickerAppId: pickerAppCtrl.text.trim(),
            );
            final imported = OAuthClientConfig.importFromGoogleJson(
              rawText,
              base: currentFormConfig,
            );
            desktopIdCtrl.text = imported.config.desktopClientId;
            desktopSecretCtrl.text = imported.config.desktopClientSecret;
            androidIdCtrl.text = imported.config.androidClientId;
            webIdCtrl.text = imported.config.webClientId;
            pickerKeyCtrl.text = imported.config.pickerApiKey;
            pickerAppCtrl.text = imported.config.pickerAppId;
            setModalState(() {
              importingJson = false;
              importFeedback = imported.summaryMessage;
              importFeedbackIsError = false;
            });
          } on FormatException catch (e) {
            setModalState(() {
              importingJson = false;
              importFeedback = e.message;
              importFeedbackIsError = true;
            });
          } catch (e) {
            setModalState(() {
              importingJson = false;
              importFeedback = 'No se pudo leer el archivo JSON: $e';
              importFeedbackIsError = true;
            });
          }
        }

        return _BoxHomeModalShell(
          title: 'Credenciales OAuth 2.0 y Google Picker',
          subtitle:
              'Almacenadas cifradas en flutter_secure_storage (nunca en inventario.db)',
          maxWidth: 620,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: BoxHomeTokens.slate50,
                  borderRadius: BorderRadius.circular(BoxHomeTokens.radiusMd),
                  border: Border.all(color: BoxHomeTokens.slate200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Importar desde Google Cloud Console (.json)',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: BoxHomeTokens.slate900,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        BoxHomeButton(
                          label: importingJson
                              ? 'Leyendo...'
                              : 'Cargar archivo JSON',
                          small: true,
                          variant: BoxHomeButtonVariant.dark,
                          leadingIcon: Icons.upload_file_outlined,
                          onPressed: importingJson ? null : handleImportJson,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Cargá el archivo client_secret_*.json descargado al crear tu cliente OAuth (App de escritorio o Aplicación web) para completar los campos automáticamente.',
                      style: TextStyle(
                        fontSize: 12,
                        color: BoxHomeTokens.slate600,
                        height: 1.4,
                      ),
                    ),
                    if (importFeedback != null) ...[
                      const SizedBox(height: 9),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: importFeedbackIsError
                              ? BoxHomeTokens.red50
                              : BoxHomeTokens.emerald50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: importFeedbackIsError
                                ? BoxHomeTokens.red200
                                : BoxHomeTokens.emerald200,
                          ),
                        ),
                        child: Text(
                          importFeedback!,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: importFeedbackIsError
                                ? BoxHomeTokens.red700
                                : BoxHomeTokens.emerald700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _fieldLabel('Client ID Escritorio (Windows / Linux — PKCE)'),
              TextField(
                controller: desktopIdCtrl,
                decoration: const InputDecoration(
                  hintText: 'xxxx.apps.googleusercontent.com',
                ),
              ),
              const SizedBox(height: 10),
              _fieldLabel(
                'Client Secret Escritorio (opcional si Google lo exige)',
              ),
              TextField(
                controller: desktopSecretCtrl,
                obscureText: true,
                decoration: const InputDecoration(hintText: 'GOCSPX-...'),
              ),
              const SizedBox(height: 10),
              _fieldLabel('Client ID Android (.apk)'),
              TextField(
                controller: androidIdCtrl,
                decoration: const InputDecoration(
                  hintText: 'xxxx.apps.googleusercontent.com',
                ),
              ),
              const SizedBox(height: 10),
              _fieldLabel('Client ID Web (para Google Picker entre cuentas)'),
              TextField(
                controller: webIdCtrl,
                decoration: const InputDecoration(
                  hintText: 'xxxx.apps.googleusercontent.com',
                ),
              ),
              const SizedBox(height: 10),
              _fieldLabel('Clave de API restringida a Google Picker API'),
              TextField(
                controller: pickerKeyCtrl,
                obscureText: true,
                decoration: const InputDecoration(hintText: 'AIza...'),
              ),
              const SizedBox(height: 10),
              _fieldLabel(
                'Número de Proyecto GCP (App ID opcional para Picker)',
              ),
              TextField(
                controller: pickerAppCtrl,
                decoration: const InputDecoration(hintText: 'Ej: 123456789012'),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  BoxHomeButton(
                    label: 'Cancelar',
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                  const SizedBox(width: 8),
                  BoxHomeButton(
                    label: 'Guardar de forma segura',
                    variant: BoxHomeButtonVariant.primary,
                    onPressed: () async {
                      Navigator.of(ctx).pop();
                      await controller.saveOAuthConfig(
                        OAuthClientConfig(
                          desktopClientId: desktopIdCtrl.text.trim(),
                          desktopClientSecret: desktopSecretCtrl.text.trim(),
                          androidClientId: androidIdCtrl.text.trim(),
                          webClientId: webIdCtrl.text.trim(),
                          pickerApiKey: pickerKeyCtrl.text.trim(),
                          pickerAppId: pickerAppCtrl.text.trim(),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        );
      },
    ),
  );
}

Future<void> showDriveFolderSetupModal(
  BuildContext context,
  BoxHomeController controller,
) async {
  final newNameCtrl = TextEditingController(
    text: 'BoxHome — Inventario Familiar',
  );

  List<DriveFileMetadata> discoveredFolders = const [];
  var loadingFolders = controller.isSignedIn && controller.isOnline;
  String? discoveryError;
  var startedDiscovery = false;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) {
        Future<void> loadDiscoveredFolders() async {
          setModalState(() {
            loadingFolders = true;
            discoveryError = null;
          });
          try {
            final found = await controller.discoverDriveInventoryFolders();
            if (!ctx.mounted) return;
            setModalState(() {
              discoveredFolders = found;
              loadingFolders = false;
            });
          } catch (e) {
            if (!ctx.mounted) return;
            setModalState(() {
              loadingFolders = false;
              discoveryError = e is DriveApiException
                  ? e.message
                  : 'No se pudieron consultar tus carpetas en Drive.';
            });
          }
        }

        if (!startedDiscovery && controller.isSignedIn && controller.isOnline) {
          startedDiscovery = true;
          Future<void>.microtask(loadDiscoveredFolders);
        }

        return _BoxHomeModalShell(
          title: 'Cambiar de inventario',
          subtitle:
              'Elegí otro de tus inventarios en Google Drive o creá uno nuevo',
          maxWidth: 590,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: BoxHomeTokens.slate50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: BoxHomeTokens.slate200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Tus inventarios en Google Drive',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        if (controller.isSignedIn)
                          BoxHomeButton(
                            label: loadingFolders ? 'Buscando...' : 'Actualizar',
                            small: true,
                            leadingIcon: Icons.refresh_rounded,
                            onPressed: loadingFolders
                                ? null
                                : loadDiscoveredFolders,
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (loadingFolders)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'Buscando inventarios de BoxHome en tu cuenta de Google Drive...',
                          style: TextStyle(
                            fontSize: 12,
                            color: BoxHomeTokens.slate500,
                          ),
                        ),
                      )
                    else if (discoveryError != null)
                      Text(
                        discoveryError!,
                        style: TextStyle(
                          fontSize: 12,
                          color: BoxHomeTokens.red700,
                        ),
                      )
                    else if (discoveredFolders.isEmpty)
                      Text(
                        'No se encontraron inventarios creados con esta cuenta. Para entrar a uno compartido, escaneá su QR.',
                        style: TextStyle(
                          fontSize: 12,
                          color: BoxHomeTokens.slate500,
                        ),
                      )
                    else
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final folder in discoveredFolders)
                            Container(
                              margin: const EdgeInsets.only(top: 7),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: BoxHomeTokens.surface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color:
                                      controller.driveBinding?.folderId ==
                                          folder.id
                                      ? BoxHomeTokens.emerald500
                                      : BoxHomeTokens.slate200,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.folder_outlined,
                                    size: 19,
                                    color: BoxHomeTokens.amber600,
                                  ),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          folder.name.isNotEmpty
                                              ? folder.name
                                              : 'Carpeta BoxHome',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: BoxHomeTokens.slate900,
                                          ),
                                        ),
                                        Text(
                                          folder.id,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: BoxHomeTokens.fontMono,
                                            fontSize: 11,
                                            color: BoxHomeTokens.slate500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  if (controller.driveBinding?.folderId ==
                                      folder.id)
                                    const BoxHomePill(
                                      text: 'Conectada',
                                      tone: BoxHomePillTone.emerald,
                                    )
                                  else
                                    BoxHomeButton(
                                      label: 'Conectar',
                                      small: true,
                                      variant: BoxHomeButtonVariant.primary,
                                      onPressed: () async {
                                        Navigator.of(ctx).pop();
                                        await controller
                                            .linkExistingDriveFolder(folder.id);
                                      },
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: BoxHomeTokens.slate50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: BoxHomeTokens.slate200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Crear un inventario nuevo',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Se crea una carpeta nueva en tu Google Drive con este nombre.',
                      style: TextStyle(
                        fontSize: 12,
                        color: BoxHomeTokens.slate500,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(controller: newNameCtrl),
                    const SizedBox(height: 10),
                    BoxHomeButton(
                      label: 'Crear inventario',
                      variant: BoxHomeButtonVariant.primary,
                      onPressed: () async {
                        final name = newNameCtrl.text.trim();
                        if (name.isEmpty) return;
                        Navigator.of(ctx).pop();
                        await controller.createNewDriveInventoryFolder(
                          folderName: name,
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class _OAuthInlinePart {
  const _OAuthInlinePart.text(this.text)
    : bold = false,
      code = false,
      url = null;
  const _OAuthInlinePart.bold(this.text)
    : bold = true,
      code = false,
      url = null;
  const _OAuthInlinePart.code(this.text)
    : bold = false,
      code = true,
      url = null;
  const _OAuthInlinePart.link(this.text, this.url)
    : bold = false,
      code = false;

  final String text;
  final bool bold;
  final bool code;
  final String? url;
}

class _OAuthStepSpec {
  const _OAuthStepSpec({
    required this.tab,
    required this.title,
    required this.route,
    required this.urlPath,
    required this.consoleUrl,
    required this.consoleLabel,
    required this.bullets,
    required this.tipParts,
  });

  final String tab;
  final String title;
  final String route;
  final String urlPath;
  final String consoleUrl;
  final String consoleLabel;
  final List<List<_OAuthInlinePart>> bullets;
  final List<_OAuthInlinePart> tipParts;
}

const List<_OAuthStepSpec> _kOAuthSteps = [
  _OAuthStepSpec(
    tab: '1. Proyecto y APIs',
    title: 'Crear proyecto y habilitar Drive + Picker',
    route: 'Menú (☰) → Productos → APIs y servicios → Biblioteca',
    urlPath: '/apis/library',
    consoleUrl: 'https://console.cloud.google.com/apis/library',
    consoleLabel: 'Abrir Biblioteca de APIs ↗',
    bullets: [
      [
        _OAuthInlinePart.text('Ingresá a '),
        _OAuthInlinePart.link(
          'Google Cloud Console',
          'https://console.cloud.google.com/',
        ),
        _OAuthInlinePart.text(' y creá o elegí un proyecto dedicado (ej. '),
        _OAuthInlinePart.code('BoxHome'),
        _OAuthInlinePart.text(').'),
      ],
      [
        _OAuthInlinePart.text('Buscá '),
        _OAuthInlinePart.link(
          'Google Drive API',
          'https://console.cloud.google.com/apis/library/drive.googleapis.com',
        ),
        _OAuthInlinePart.text(' y presioná '),
        _OAuthInlinePart.bold('Habilitar'),
        _OAuthInlinePart.text('.'),
      ],
      [
        _OAuthInlinePart.text('Buscá '),
        _OAuthInlinePart.link(
          'Google Picker API',
          'https://console.cloud.google.com/apis/library/picker.googleapis.com',
        ),
        _OAuthInlinePart.text(' y presioná '),
        _OAuthInlinePart.bold('Habilitar'),
        _OAuthInlinePart.text(
          ' (permite autorizar carpetas compartidas entre cuentas Google distintas).',
        ),
      ],
    ],
    tipParts: [
      _OAuthInlinePart.text(
        'Si una API ya estaba activa, vas a ver el estado "API habilitada" en lugar del botón Habilitar.',
      ),
    ],
  ),
  _OAuthStepSpec(
    tab: '2. Marca',
    title: 'Configurar Información de la marca',
    route:
        'APIs y servicios → Pantalla de consentimiento de OAuth → Información de la marca',
    urlPath: '/auth/branding',
    consoleUrl: 'https://console.cloud.google.com/auth/branding',
    consoleLabel: 'Abrir Información de la marca ↗',
    bullets: [
      [
        _OAuthInlinePart.text('Completá '),
        _OAuthInlinePart.bold('Nombre de la aplicación'),
        _OAuthInlinePart.text(' ('),
        _OAuthInlinePart.code('BoxHome'),
        _OAuthInlinePart.text('), '),
        _OAuthInlinePart.bold('Correo electrónico de asistencia al usuario'),
        _OAuthInlinePart.text(' y subí el '),
        _OAuthInlinePart.bold('Logotipo de la app'),
        _OAuthInlinePart.text('.'),
      ],
      [
        _OAuthInlinePart.text('En '),
        _OAuthInlinePart.bold('Dominio de la app'),
        _OAuthInlinePart.text(
          ', cargá la página principal, Política de Privacidad, Condiciones del Servicio y los Dominios autorizados.',
        ),
      ],
      [
        _OAuthInlinePart.text('Agregá tu correo en '),
        _OAuthInlinePart.bold('Información de contacto del desarrollador'),
        _OAuthInlinePart.text(' y tocá '),
        _OAuthInlinePart.bold('Guardar'),
        _OAuthInlinePart.text('.'),
      ],
    ],
    tipParts: [
      _OAuthInlinePart.text(
        'La entrada clásica "Pantalla de consentimiento de OAuth" redirige directo a ',
      ),
      _OAuthInlinePart.link(
        'Google Auth Platform',
        'https://console.cloud.google.com/auth/overview',
      ),
      _OAuthInlinePart.text('.'),
    ],
  ),
  _OAuthStepSpec(
    tab: '3. Permisos',
    title: 'Elegir el permiso no sensible drive.file',
    route: 'Google Auth Platform → Acceso a los datos → Agregar o quitar permisos',
    urlPath: '/auth/scopes',
    consoleUrl: 'https://console.cloud.google.com/auth/scopes',
    consoleLabel: 'Abrir Acceso a los datos ↗',
    bullets: [
      [
        _OAuthInlinePart.text('Tocá '),
        _OAuthInlinePart.bold('Agregar o quitar permisos'),
        _OAuthInlinePart.text(' en '),
        _OAuthInlinePart.link(
          'Acceso a los datos',
          'https://console.cloud.google.com/auth/scopes',
        ),
        _OAuthInlinePart.text(' y filtrá la tabla por '),
        _OAuthInlinePart.link(
          'Google Drive API',
          'https://console.cloud.google.com/apis/library/drive.googleapis.com',
        ),
        _OAuthInlinePart.text('.'),
      ],
      [
        _OAuthInlinePart.text('Marcá únicamente '),
        _OAuthInlinePart.code('.../auth/drive.file'),
        _OAuthInlinePart.text(' (aparece sin ícono de candado, bajo '),
        _OAuthInlinePart.bold('Tus permisos no sensibles'),
        _OAuthInlinePart.text(').'),
      ],
      [
        _OAuthInlinePart.text('Si querés mostrar el correo conectado, sumá '),
        _OAuthInlinePart.code('openid'),
        _OAuthInlinePart.text(' / '),
        _OAuthInlinePart.code('email'),
        _OAuthInlinePart.text(' y guardá con '),
        _OAuthInlinePart.bold('Actualizar → Save'),
        _OAuthInlinePart.text('.'),
      ],
    ],
    tipParts: [
      _OAuthInlinePart.text(
        'Nunca marques .../auth/drive (con candado): es un alcance restringido que exige auditoría paga de seguridad.',
      ),
    ],
  ),
  _OAuthStepSpec(
    tab: '4. Público',
    title: 'Elegir modo Prueba o En producción',
    route: 'Google Auth Platform → Público y Centro de verificación',
    urlPath: '/auth/audience',
    consoleUrl: 'https://console.cloud.google.com/auth/audience',
    consoleLabel: 'Abrir Público ↗',
    bullets: [
      [
        _OAuthInlinePart.text('En '),
        _OAuthInlinePart.link(
          'Público',
          'https://console.cloud.google.com/auth/audience',
        ),
        _OAuthInlinePart.text(', dejá '),
        _OAuthInlinePart.bold('Tipo de usuario'),
        _OAuthInlinePart.text(' configurado en '),
        _OAuthInlinePart.bold('Usuarios externos'),
        _OAuthInlinePart.text('.'),
      ],
      [
        _OAuthInlinePart.text('En modo '),
        _OAuthInlinePart.bold('Prueba'),
        _OAuthInlinePart.text(
          ', solo pueden iniciar sesión los correos cargados en Usuarios de prueba (máx. 100) y la sesión caduca cada 7 días (sin perder datos: solo pide volver a iniciar sesión).',
        ),
      ],
      [
        _OAuthInlinePart.text('Tocá '),
        _OAuthInlinePart.bold('Publicar aplicación'),
        _OAuthInlinePart.text(' para pasar a '),
        _OAuthInlinePart.bold('En producción'),
        _OAuthInlinePart.text(
          ': elimina el vencimiento de 7 días y permite entrar a cualquier correo que agregues desde ',
        ),
        _OAuthInlinePart.bold('Agregar persona'),
        _OAuthInlinePart.text('. Luego completá el '),
        _OAuthInlinePart.link(
          'Centro de verificación',
          'https://console.cloud.google.com/auth/verification',
        ),
        _OAuthInlinePart.text(' (Branding + Data access).'),
      ],
    ],
    tipParts: [
      _OAuthInlinePart.text(
        'Como drive.file es no sensible, pasar a producción es gratuito y no requiere auditoría CASA.',
      ),
    ],
  ),
  _OAuthStepSpec(
    tab: '5. Clientes y Clave',
    title: 'Crear Cliente OAuth y Clave de API (Picker + Lectura)',
    route: 'Google Auth Platform → Clientes y APIs y servicios → Credenciales',
    urlPath: '/auth/clients/create',
    consoleUrl: 'https://console.cloud.google.com/auth/clients/create',
    consoleLabel: 'Abrir Crear cliente ↗',
    bullets: [
      [
        _OAuthInlinePart.bold('Cliente OAuth (Windows, Linux y Android): '),
        _OAuthInlinePart.text('en '),
        _OAuthInlinePart.link(
          'Crear cliente',
          'https://console.cloud.google.com/auth/clients/create',
        ),
        _OAuthInlinePart.text(' elegí '),
        _OAuthInlinePart.bold('App de escritorio'),
        _OAuthInlinePart.text(' (OAuth 2.0 + PKCE sobre loopback '),
        _OAuthInlinePart.code('127.0.0.1'),
        _OAuthInlinePart.text(' con retorno automático '),
        _OAuthInlinePart.code('boxhome://oauth-return'),
        _OAuthInlinePart.text(' en Android) y tocá '),
        _OAuthInlinePart.bold('Descargar JSON'),
        _OAuthInlinePart.text('.'),
      ],
      [
        _OAuthInlinePart.bold('Clave de API (Google Picker y lectura sin cuenta): '),
        _OAuthInlinePart.text('en '),
        _OAuthInlinePart.link(
          'Credenciales',
          'https://console.cloud.google.com/apis/credentials',
        ),
        _OAuthInlinePart.text(' tocá '),
        _OAuthInlinePart.bold('+ Crear credenciales → Clave de API'),
        _OAuthInlinePart.text(' y en '),
        _OAuthInlinePart.bold('Restricciones de API'),
        _OAuthInlinePart.text(' marcá únicamente '),
        _OAuthInlinePart.link(
          'Google Picker API',
          'https://console.cloud.google.com/apis/library/picker.googleapis.com',
        ),
        _OAuthInlinePart.text(' y '),
        _OAuthInlinePart.link(
          'Google Drive API',
          'https://console.cloud.google.com/apis/library/drive.googleapis.com',
        ),
        _OAuthInlinePart.text(' (no hace falta cliente Web aparte).'),
      ],
      [
        _OAuthInlinePart.bold('Carga rápida en BoxHome: '),
        _OAuthInlinePart.text('en '),
        _OAuthInlinePart.bold('Configurar credenciales OAuth / Picker'),
        _OAuthInlinePart.text(', tocá '),
        _OAuthInlinePart.bold('Cargar archivo JSON'),
        _OAuthInlinePart.text(' sobre '),
        _OAuthInlinePart.code('client_secret_*.json'),
        _OAuthInlinePart.text(
          ' (autocompleta Client ID, Client Secret y App ID) y pegá la Clave de API.',
        ),
      ],
      [
        _OAuthInlinePart.bold('Builds oficiales sin configuración manual: '),
        _OAuthInlinePart.text(
          'al compilar releases con ',
        ),
        _OAuthInlinePart.code('--dart-define-from-file'),
        _OAuthInlinePart.text(
          ' (fuera de Git), cualquier usuario que instale la app inicia sesión directo sin importar archivos JSON.',
        ),
      ],
    ],
    tipParts: [
      _OAuthInlinePart.text(
        'En Linux sin KWallet ni gnome-keyring, BoxHome guarda la sesión cifrada en una bóveda local (permisos 0600) sin mostrar errores ni pedir contraseñas.',
      ),
    ],
  ),
  _OAuthStepSpec(
    tab: '6. Compartir',
    title: 'Sincronizar, invitar editores o habilitar solo lectura',
    route: 'BoxHome → Compartir y Ajustes',
    urlPath: 'boxhome://conectar?folder=<ID>',
    consoleUrl: 'https://drive.google.com/',
    consoleLabel: 'Abrir Google Drive ↗',
    bullets: [
      [
        _OAuthInlinePart.bold('Vincular o recuperar tu carpeta: '),
        _OAuthInlinePart.text(
          'tras iniciar sesión, BoxHome detecta automáticamente tus carpetas existentes en Drive (1 clic para reconectar) o te permite crear una nueva o pegar su enlace de Google Drive.',
        ),
      ],
      [
        _OAuthInlinePart.bold('Agregar persona (Editor): '),
        _OAuthInlinePart.text('tocá '),
        _OAuthInlinePart.bold('Agregar persona'),
        _OAuthInlinePart.text(
          ' e ingresá el correo de Google del familiar. BoxHome le da permiso de Editor en Drive, lista quién tiene acceso y te deja revocarlo con ',
        ),
        _OAuthInlinePart.code('×'),
        _OAuthInlinePart.text('.'),
      ],
      [
        _OAuthInlinePart.bold('Cómo entra el familiar por QR: '),
        _OAuthInlinePart.text(
          'escanea tu código QR → toca Conectar dispositivo → inicia sesión con su Google. Si es otra cuenta, Google Picker se abre automáticamente en ',
        ),
        _OAuthInlinePart.bold('Compartidos conmigo'),
        _OAuthInlinePart.text(' para confirmar la carpeta una sola vez.'),
      ],
      [
        _OAuthInlinePart.bold('Modo solo lectura sin cuenta: '),
        _OAuthInlinePart.text(
          'siempre está habilitado: cualquiera que escanee tu QR puede consultar almacenes, cajas y fotos sin iniciar sesión (y loguearse después si desea editar).',
        ),
      ],
    ],
    tipParts: [
      _OAuthInlinePart.text(
        'Los cambios se guardan primero en local al instante y se suben a Google Drive en segundo plano mostrando el porcentaje de progreso en la barra superior.',
      ),
    ],
  ),
];

Widget _buildOAuthRichText(
  List<_OAuthInlinePart> parts, {
  required TextStyle baseStyle,
  required Color linkColor,
}) {
  return Text.rich(
    TextSpan(
      style: baseStyle,
      children: [
        for (final part in parts)
          if (part.url != null)
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: _InlineExternalLink(
                label: part.text,
                url: part.url!,
                color: linkColor,
                fontSize: baseStyle.fontSize ?? 13.5,
              ),
            )
          else if (part.code)
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: BoxHomeTokens.slate100,
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  part.text,
                  style: TextStyle(
                    fontFamily: BoxHomeTokens.fontMono,
                    fontSize: (baseStyle.fontSize ?? 13.5) - 1.2,
                    color: BoxHomeTokens.slate800,
                  ),
                ),
              ),
            )
          else
            TextSpan(
              text: part.text,
              style: part.bold
                  ? baseStyle.copyWith(fontWeight: FontWeight.w700)
                  : baseStyle,
            ),
      ],
    ),
  );
}

class _InlineExternalLink extends StatefulWidget {
  const _InlineExternalLink({
    required this.label,
    required this.url,
    required this.color,
    required this.fontSize,
  });

  final String label;
  final String url;
  final Color color;
  final double fontSize;

  @override
  State<_InlineExternalLink> createState() => _InlineExternalLinkState();
}

class _InlineExternalLinkState extends State<_InlineExternalLink> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: () {
          launchUrl(
            Uri.parse(widget.url),
            mode: LaunchMode.externalApplication,
          );
        },
        child: Tooltip(
          message: widget.url,
          child: Text(
            '${widget.label} ↗',
            style: TextStyle(
              fontSize: widget.fontSize,
              fontWeight: FontWeight.w700,
              color: _hovered ? BoxHomeTokens.amber600 : widget.color,
              decoration: TextDecoration.underline,
              decorationColor: _hovered ? BoxHomeTokens.amber600 : widget.color,
            ),
          ),
        ),
      ),
    );
  }
}

/// Modal tutorial interactivo en 6 pestañas para configurar credenciales OAuth.
Future<void> showOAuthTutorialModal(BuildContext context) async {
  var stepIdx = 0;
  final guideUri = Uri.parse(
    'https://github.com/Tiago-Pujia/BoxHome/blob/develop/docs/google_drive_oauth.md',
  );

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) {
        final step = _kOAuthSteps[stepIdx];
        return _BoxHomeModalShell(
          title: 'Configurar OAuth en Google Drive',
          subtitle:
              'Tutorial rápido en ${_kOAuthSteps.length} pasos para conectar tu nube',
          maxWidth: 720,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: BoxHomeTokens.slate100,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: BoxHomeTokens.slate200),
                ),
                child: Wrap(
                  spacing: 5,
                  runSpacing: 5,
                  children: [
                    for (var i = 0; i < _kOAuthSteps.length; i++)
                      InkWell(
                        onTap: () => setModalState(() => stepIdx = i),
                        borderRadius: BorderRadius.circular(9),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: i == stepIdx
                                ? BoxHomeTokens.surface
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(9),
                            boxShadow: i == stepIdx
                                ? BoxHomeTokens.cardShadow
                                : null,
                          ),
                          child: Text(
                            _kOAuthSteps[i].tab,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: i == stepIdx
                                  ? BoxHomeTokens.slate900
                                  : BoxHomeTokens.slate600,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: BoxHomeTokens.slate50,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: BoxHomeTokens.slate200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        BoxHomePill(
                          text: 'Paso ${stepIdx + 1} de ${_kOAuthSteps.length}',
                          tone: BoxHomePillTone.id,
                        ),
                        BoxHomeButton(
                          label: step.consoleLabel,
                          small: true,
                          onPressed: () {
                            launchUrl(
                              Uri.parse(step.consoleUrl),
                              mode: LaunchMode.externalApplication,
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      step.title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: BoxHomeTokens.slate900,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: BoxHomeTokens.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: BoxHomeTokens.slate200),
                      ),
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Text(
                            'Ruta:',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: BoxHomeTokens.slate500,
                            ),
                          ),
                          Text(
                            step.route,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: BoxHomeTokens.slate800,
                            ),
                          ),
                          InkWell(
                            onTap: () {
                              launchUrl(
                                Uri.parse(step.consoleUrl),
                                mode: LaunchMode.externalApplication,
                              );
                            },
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: BoxHomeTokens.slate100,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${step.urlPath} ↗',
                                style: TextStyle(
                                  fontFamily: BoxHomeTokens.fontMono,
                                  fontSize: 12,
                                  color: BoxHomeTokens.amber700,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (var b = 0; b < step.bullets.length; b++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${b + 1}. ',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                            Expanded(
                              child: _buildOAuthRichText(
                                step.bullets[b],
                                baseStyle: TextStyle(
                                  fontSize: 13.5,
                                  color: BoxHomeTokens.slate800,
                                  height: 1.5,
                                ),
                                linkColor: BoxHomeTokens.amber700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: BoxHomeTokens.amber50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0x59D97706)),
                      ),
                      child: _buildOAuthRichText(
                        step.tipParts,
                        baseStyle: TextStyle(
                          fontSize: 12.5,
                          color: BoxHomeTokens.amber700,
                          height: 1.45,
                        ),
                        linkColor: BoxHomeTokens.amber700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 10,
                children: [
                  BoxHomeButton(
                    label: 'Ver guía detallada en GitHub ↗',
                    small: true,
                    onPressed: () {
                      launchUrl(
                        guideUri,
                        mode: LaunchMode.externalApplication,
                      );
                    },
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      BoxHomeButton(
                        label: '← Anterior',
                        small: true,
                        onPressed: stepIdx == 0
                            ? null
                            : () => setModalState(() => stepIdx--),
                      ),
                      const SizedBox(width: 8),
                      if (stepIdx < _kOAuthSteps.length - 1)
                        BoxHomeButton(
                          label: 'Siguiente →',
                          small: true,
                          variant: BoxHomeButtonVariant.primary,
                          onPressed: () => setModalState(() => stepIdx++),
                        )
                      else
                        BoxHomeButton(
                          label: 'Finalizar',
                          small: true,
                          variant: BoxHomeButtonVariant.dark,
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// Modal de confirmación al abrir un enlace `boxhome://conectar?folder=<ID>`.
Future<void> showSharedFolderInviteModal(
  BuildContext context,
  BoxHomeController controller,
  String folderId,
) async {
  var confirmed = false;
  await showDialog<void>(
    context: context,
    builder: (ctx) => _BoxHomeModalShell(
      title: 'Vincular inventario compartido',
      maxWidth: 460,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Se detectó una invitación para conectarte a la carpeta compartida del hogar.',
            style: TextStyle(
              fontSize: 13,
              color: BoxHomeTokens.slate500,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: BoxHomeTokens.slate100,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: BoxHomeTokens.slate200),
            ),
            child: Text(
              'boxhome://conectar?folder=$folderId',
              style: TextStyle(
                fontFamily: BoxHomeTokens.fontMono,
                fontSize: 12,
                color: BoxHomeTokens.slate700,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            controller.isSignedIn
                ? 'Al aceptar, este dispositivo podrá ver y actualizar el inventario con tu cuenta de Google Drive.'
                : 'Podés entrar al instante sin cuenta en modo solo lectura, o iniciar sesión con Google para editar el inventario.',
            style: TextStyle(
              fontSize: 13,
              color: BoxHomeTokens.slate700,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 18),
          if (!controller.isSignedIn) ...[
            BoxHomeButton(
              label: 'Ver sin cuenta (solo lectura)',
              variant: BoxHomeButtonVariant.primary,
              leadingIcon: Icons.visibility_outlined,
              expandWidth: true,
              onPressed: () async {
                confirmed = true;
                Navigator.of(ctx).pop();
                await controller.confirmPendingInviteReadOnly(folderId);
              },
            ),
            const SizedBox(height: 8),
            BoxHomeButton(
              label: 'Conectar dispositivo',
              variant: BoxHomeButtonVariant.dark,
              leadingIcon: Icons.edit_outlined,
              expandWidth: true,
              onPressed: () async {
                confirmed = true;
                Navigator.of(ctx).pop();
                await controller.confirmPendingInviteFolder(folderId);
              },
            ),
            const SizedBox(height: 8),
            BoxHomeButton(
              label: 'Cancelar',
              expandWidth: true,
              onPressed: () {
                controller.dismissPendingInviteModal();
                Navigator.of(ctx).pop();
              },
            ),
          ] else
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                BoxHomeButton(
                  label: 'Cancelar',
                  onPressed: () {
                    controller.dismissPendingInviteModal();
                    Navigator.of(ctx).pop();
                  },
                ),
                BoxHomeButton(
                  label: 'Conectar dispositivo',
                  variant: BoxHomeButtonVariant.primary,
                  onPressed: () async {
                    confirmed = true;
                    Navigator.of(ctx).pop();
                    await controller.confirmPendingInviteFolder(folderId);
                  },
                ),
              ],
            ),
        ],
      ),
    ),
  );
  if (!confirmed && controller.pendingInviteModalFolderId == folderId) {
    controller.dismissPendingInviteModal();
  }
}

/// Se muestra cuando la cuenta recién conectada no tiene ningún inventario:
/// evita que una persona invitada cree por error un inventario vacío propio.
/// Aviso al tocar "Explorar primero" en la introducción sin haber iniciado
/// sesión. Devuelve `true` si elige iniciar sesión, `false` si sigue
/// explorando y `null` si cierra el aviso.
Future<bool?> showExploreWithoutSignInModal(BuildContext context) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => _BoxHomeModalShell(
      title: 'Todavía no iniciaste sesión',
      maxWidth: 460,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: BoxHomeTokens.amber50,
              borderRadius: BorderRadius.circular(BoxHomeTokens.radiusMd),
              border: Border.all(color: BoxHomeTokens.amber100),
            ),
            child: Text(
              'Sin sesión, lo que cargues queda solo en este dispositivo: no se '
              'guarda en tu Google Drive ni lo ven los de tu casa. Cuando inicies '
              'sesión se sube automáticamente.',
              style: TextStyle(
                fontSize: 13,
                color: BoxHomeTokens.amber700,
                height: 1.45,
              ),
            ),
          ),
          const SizedBox(height: 18),
          BoxHomeButton(
            label: 'Iniciar sesión con Google',
            variant: BoxHomeButtonVariant.primary,
            expandWidth: true,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
          const SizedBox(height: 8),
          BoxHomeButton(
            label: 'Explorar sin sesión',
            expandWidth: true,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
        ],
      ),
    ),
  );
}

Future<void> showFirstInventoryChoiceModal(
  BuildContext context,
  BoxHomeController controller,
) async {
  var answered = false;
  await showDialog<void>(
    context: context,
    builder: (ctx) => _BoxHomeModalShell(
      title: 'Todavía no tenés un inventario',
      maxWidth: 460,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'No encontramos ningún inventario de BoxHome en tu Google Drive.',
            style: TextStyle(
              fontSize: 13,
              color: BoxHomeTokens.slate700,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Si alguien te invitó a su inventario, no crees uno nuevo: escaneá el QR que te muestra o abrí el enlace boxhome:// que te pasó.',
            style: TextStyle(
              fontSize: 13,
              color: BoxHomeTokens.slate500,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 18),
          BoxHomeButton(
            label: 'Crear mi inventario',
            variant: BoxHomeButtonVariant.primary,
            leadingIcon: Icons.add_to_drive_outlined,
            expandWidth: true,
            onPressed: () async {
              answered = true;
              Navigator.of(ctx).pop();
              await controller.createFirstInventory();
            },
          ),
          const SizedBox(height: 8),
          BoxHomeButton(
            label: 'Me invitaron: escanear QR',
            variant: BoxHomeButtonVariant.dark,
            leadingIcon: Icons.qr_code_scanner_rounded,
            expandWidth: true,
            onPressed: () {
              answered = true;
              Navigator.of(ctx).pop();
              controller.chooseInvitedInventory();
            },
          ),
        ],
      ),
    ),
  );
  if (!answered) controller.dismissFirstInventoryChoice();
}

/// Modal rápido para compartir la carpeta de Google Drive del inventario con
/// otra persona ingresando únicamente su correo de Google.
Future<void> showShareWithPersonModal(
  BuildContext context,
  BoxHomeController controller,
) async {
  final emailCtrl = TextEditingController();
  var submitting = false;
  String? inlineError;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) {
        Future<void> handleSubmit() async {
          if (submitting) return;
          final raw = emailCtrl.text.trim();
          if (raw.isEmpty ||
              !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(raw)) {
            setModalState(() {
              inlineError = 'Ingresá un correo de Google válido (ej. familiar@gmail.com).';
            });
            return;
          }
          setModalState(() {
            submitting = true;
            inlineError = null;
          });
          final ok = await controller.shareInventoryWithEmail(raw);
          if (!ctx.mounted) return;
          if (ok) {
            Navigator.of(ctx).pop();
          } else {
            setModalState(() {
              submitting = false;
            });
          }
        }

        return _BoxHomeModalShell(
          title: 'Agregar persona al inventario',
          maxWidth: 460,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Ingresá el correo de Google de la persona que querés sumar a tu casa. BoxHome le dará permiso de Editor automáticamente en tu carpeta de Google Drive.',
                style: TextStyle(
                  fontSize: 13,
                  color: BoxHomeTokens.slate600,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 14),
              _fieldLabel('Correo de Google *'),
              TextField(
                controller: emailCtrl,
                autofocus: true,
                enabled: !submitting,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => handleSubmit(),
                decoration: const InputDecoration(
                  hintText: 'familiar@gmail.com',
                ),
              ),
              if (inlineError != null) ...[
                const SizedBox(height: 8),
                Text(
                  inlineError!,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: BoxHomeTokens.red600,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: BoxHomeTokens.slate50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: BoxHomeTokens.slate200),
                ),
                child: Text(
                  'Después solo tiene que escanear tu código QR desde su celular e iniciar sesión con su cuenta de Google.',
                  style: TextStyle(
                    fontSize: 12,
                    color: BoxHomeTokens.slate600,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  BoxHomeButton(
                    label: 'Cancelar',
                    onPressed: submitting ? null : () => Navigator.of(ctx).pop(),
                  ),
                  BoxHomeButton(
                    label: submitting ? 'Agregando...' : 'Agregar como editor',
                    variant: BoxHomeButtonVariant.primary,
                    leadingIcon: Icons.person_add_alt_1_rounded,
                    onPressed: submitting ? null : handleSubmit,
                  ),
                ],
              ),
            ],
          ),
        );
      },
    ),
  );
  emailCtrl.dispose();
}
