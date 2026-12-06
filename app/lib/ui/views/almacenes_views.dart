import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qr/boxhome_qr.dart';
import '../../core/theme/boxhome_tokens.dart';
import '../../data/local/boxhome_database.dart';
import '../../data/models/inventory_models.dart';
import '../../state/boxhome_controller.dart';
import '../modals/inventory_modals.dart';
import '../widgets/boxhome_primitives.dart';
import '../widgets/browser_ux_widgets.dart';
import '../widgets/photo_widgets.dart';

/// Vista principal de inicio (`viewAlmacenes` en `prototipo/js/app.js`):
/// buscador instantáneo `FTS5`, tarjetas de resumen `.stats-strip`,
/// pestañas `Espacios del hogar` / `Catálogo reutilizable` y grilla responsiva.
class AlmacenesHomeView extends StatefulWidget {
  const AlmacenesHomeView({
    super.key,
    required this.controller,
    required this.isMobile,
  });

  final BoxHomeController controller;
  final bool isMobile;

  @override
  State<AlmacenesHomeView> createState() => _AlmacenesHomeViewState();
}

class _AlmacenesHomeViewState extends State<AlmacenesHomeView> {
  late final TextEditingController _searchCtrl;
  final FocusNode _searchFocusNode = FocusNode();
  int _lastFocusSignal = 0;

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController(text: widget.controller.searchQuery);
    _lastFocusSignal = widget.controller.focusGlobalSearchSignal;
  }

  @override
  void didUpdateWidget(covariant AlmacenesHomeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_searchCtrl.text != widget.controller.searchQuery) {
      _searchCtrl.value = TextEditingValue(
        text: widget.controller.searchQuery,
        selection: TextSelection.collapsed(
          offset: widget.controller.searchQuery.length,
        ),
      );
    }
    if (widget.controller.focusGlobalSearchSignal != _lastFocusSignal) {
      _lastFocusSignal = widget.controller.focusGlobalSearchSignal;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _searchFocusNode.requestFocus();
          _searchCtrl.selection = TextSelection(
            baseOffset: 0,
            extentOffset: _searchCtrl.text.length,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final hasQuery = c.searchQuery.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Barra de búsqueda hero FTS5 (.search-hero)
        Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.fromLTRB(14, 5, 8, 5),
          decoration: BoxDecoration(
            color: BoxHomeTokens.surface,
            borderRadius: BorderRadius.circular(BoxHomeTokens.radiusMd),
            border: Border.all(color: BoxHomeTokens.slate300, width: 1.5),
            boxShadow: BoxHomeTokens.cardShadow,
          ),
          child: Row(
            children: [
              const Icon(
                Icons.search_rounded,
                size: 19,
                color: BoxHomeTokens.slate500,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  focusNode: _searchFocusNode,
                  onChanged: c.setSearchQuery,
                  decoration: const InputDecoration(
                    hintText:
                        'Buscar artículo, caja o #ID (ej. luces, #14, hdmi)...',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 6),
                  ),
                  style: const TextStyle(fontSize: 14.5),
                ),
              ),
              if (hasQuery)
                BoxHomeButton(
                  label: 'Limpiar',
                  small: true,
                  onPressed: () {
                    _searchCtrl.clear();
                    c.setSearchQuery('');
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (hasQuery)
          _FtsSearchResultsBody(controller: c)
        else
          _DefaultAlmacenesBody(controller: c, isMobile: widget.isMobile),
      ],
    );
  }
}

class _FtsSearchResultsBody extends StatelessWidget {
  const _FtsSearchResultsBody({required this.controller});

  final BoxHomeController controller;

  @override
  Widget build(BuildContext context) {
    final q = controller.searchQuery.trim();
    final res = controller.searchFts5(q);
    if (res.totalCount == 0) {
      return BoxHomeCard(
        child: Text(
          'No encontramos resultados activos para "$q".',
          style: const TextStyle(color: BoxHomeTokens.slate500),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (res.productos.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: Text(
              'Objetos encontrados (${res.productos.length})',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          for (final row in res.productos)
            _SearchResultRow(
              leading: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        row.item.nombre,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                        ),
                      ),
                      if (row.item.mostrarCantidad)
                        BoxHomePill(
                          text: '${row.item.cantidad} unid.',
                          tone: BoxHomePillTone.id,
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${row.almacen.ubicacion} → Caja #${row.caja.idCaja} · ${row.caja.nombre}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: BoxHomeTokens.slate600,
                    ),
                  ),
                  if ((row.item.descripcion ?? '').trim().isNotEmpty)
                    Text(
                      row.item.descripcion!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: BoxHomeTokens.slate500,
                      ),
                    ),
                ],
              ),
              actionLabel: 'Abrir caja →',
              onAction: () => controller.navigate(
                BoxHomeView.cajaDetail,
                idCaja: row.caja.idCaja,
              ),
            ),
        ],
        if (res.cajas.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 8),
            child: Text(
              'Cajas (${res.cajas.length})',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          for (final box in res.cajas)
            Builder(
              builder: (_) {
                final alm = controller.db?.getAlmacenById(box.idAlmacen);
                final count =
                    controller.db?.getActiveItemsInCaja(box.idCaja).length ?? 0;
                return _SearchResultRow(
                  leading: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          BoxHomePill(
                            text: '#${box.idCaja}',
                            tone: BoxHomePillTone.id,
                          ),
                          Text(
                            box.nombre,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${alm?.ubicacion ?? ''} · $count ${count == 1 ? 'artículo' : 'artículos'}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: BoxHomeTokens.slate500,
                        ),
                      ),
                    ],
                  ),
                  actionLabel: 'Abrir caja →',
                  onAction: () => controller.navigate(
                    BoxHomeView.cajaDetail,
                    idCaja: box.idCaja,
                  ),
                );
              },
            ),
        ],
        if (res.almacenes.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 8),
            child: Text(
              'Almacenes (${res.almacenes.length})',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          for (final alm in res.almacenes)
            _SearchResultRow(
              leading: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    alm.ubicacion,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                    ),
                  ),
                  if ((alm.descripcion ?? '').isNotEmpty)
                    Text(
                      alm.descripcion!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: BoxHomeTokens.slate500,
                      ),
                    ),
                ],
              ),
              actionLabel: 'Ver cajas →',
              onAction: () => controller.navigate(
                BoxHomeView.almacenDetail,
                idAlmacen: alm.idAlmacen,
              ),
            ),
        ],
      ],
    );
  }
}

class _SearchResultRow extends StatelessWidget {
  const _SearchResultRow({
    required this.leading,
    required this.actionLabel,
    required this.onAction,
  });

  final Widget leading;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: BoxHomeTokens.surface,
        borderRadius: BorderRadius.circular(BoxHomeTokens.radiusMd),
        border: Border.all(color: BoxHomeTokens.slate200),
      ),
      child: Row(
        children: [
          Expanded(child: leading),
          const SizedBox(width: 12),
          BoxHomeButton(
            label: actionLabel,
            small: true,
            variant: BoxHomeButtonVariant.dark,
            onPressed: onAction,
          ),
        ],
      ),
    );
  }
}

class _DefaultAlmacenesBody extends StatelessWidget {
  const _DefaultAlmacenesBody({
    required this.controller,
    required this.isMobile,
  });

  final BoxHomeController controller;
  final bool isMobile;

  @override
  Widget build(BuildContext context) {
    final almacenes = controller.activeAlmacenes;
    final cajas = controller.activeCajas;
    final catalogo = controller.activeCatalogo;
    final totalItems = controller.totalActiveItems;
    final screenW = MediaQuery.sizeOf(context).width;
    final compactStats = isMobile || screenW <= BoxHomeTokens.compactStatsBreakpoint;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Stats strip (.stats-strip)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: BoxHomeStatBox(
                  value: almacenes.length,
                  label: 'Almacenes activos',
                  icon: Icons.home_outlined,
                  tone: StatTone.slate,
                  compact: compactStats,
                ),
              ),
              SizedBox(width: compactStats ? 8 : 12),
              Expanded(
                child: BoxHomeStatBox(
                  value: cajas.length,
                  label: 'Cajas activas',
                  icon: Icons.inventory_2_outlined,
                  tone: StatTone.amber,
                  compact: compactStats,
                ),
              ),
              SizedBox(width: compactStats ? 8 : 12),
              Expanded(
                child: BoxHomeStatBox(
                  value: totalItems,
                  label: 'Artículos guardados',
                  icon: Icons.layers_outlined,
                  tone: StatTone.sky,
                  compact: compactStats,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Home Mode Tabs (.home-tabs)
        Align(
          alignment: isMobile ? Alignment.center : Alignment.centerLeft,
          child: Container(
            width: isMobile ? double.infinity : null,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: BoxHomeTokens.slate100,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: BoxHomeTokens.slate200),
            ),
            child: isMobile
                ? Row(
                    children: [
                      Expanded(
                        child: _HomeTabButton(
                          label: 'Espacios del hogar',
                          count: almacenes.length,
                          active: controller.homeTab == HomeModeTab.almacenes,
                          onTap: () =>
                              controller.setHomeTab(HomeModeTab.almacenes),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _HomeTabButton(
                          label: 'Catálogo reutilizable',
                          count: catalogo.length,
                          active: controller.homeTab == HomeModeTab.catalogo,
                          onTap: () =>
                              controller.setHomeTab(HomeModeTab.catalogo),
                        ),
                      ),
                    ],
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _HomeTabButton(
                        label: 'Espacios del hogar',
                        count: almacenes.length,
                        active: controller.homeTab == HomeModeTab.almacenes,
                        onTap: () =>
                            controller.setHomeTab(HomeModeTab.almacenes),
                      ),
                      const SizedBox(width: 6),
                      _HomeTabButton(
                        label: 'Catálogo reutilizable',
                        count: catalogo.length,
                        active: controller.homeTab == HomeModeTab.catalogo,
                        onTap: () =>
                            controller.setHomeTab(HomeModeTab.catalogo),
                      ),
                    ],
                  ),
          ),
        ),
        const SizedBox(height: 16),

        if (controller.homeTab == HomeModeTab.catalogo)
          _CatalogoSection(
            controller: controller,
            catalogo: catalogo,
            isMobile: isMobile,
          )
        else ...[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              const Text(
                'Espacios del hogar',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              BoxHomeButton(
                label: '+ Nuevo Almacén',
                small: true,
                variant: BoxHomeButtonVariant.primary,
                onPressed: () => showAlmacenModal(context, controller),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (almacenes.isEmpty)
            BoxHomeCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'No hay almacenes activos todavía.',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: BoxHomeTokens.slate900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    controller.isDriveFolderLinked
                        ? 'Creá el primer espacio con "+ Nuevo Almacén" o restaurá alguno desde Papelera.'
                        : 'Podés conectar tu carpeta compartida de Google Drive en Ajustes, crear tu primer almacén desde cero o cargar los datos de ejemplo para explorar la interfaz.',
                    style: const TextStyle(color: BoxHomeTokens.slate600),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (!controller.isDriveFolderLinked) ...[
                        BoxHomeButton(
                          label: 'Conectar Google Drive',
                          small: true,
                          variant: BoxHomeButtonVariant.dark,
                          onPressed: () =>
                              controller.navigate(BoxHomeView.settings),
                        ),
                        BoxHomeButton(
                          label: 'Cargar datos de ejemplo en SQLite',
                          small: true,
                          onPressed: controller.loadDemoDataIntoLocalSqlite,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            )
          else
            ResponsiveCardGrid(
              isMobile: isMobile,
              children: [
                for (final alm in almacenes)
                  _AlmacenEntityCard(controller: controller, almacen: alm),
              ],
            ),
        ],
      ],
    );
  }
}

class _HomeTabButton extends StatelessWidget {
  const _HomeTabButton({
    required this.label,
    required this.count,
    required this.active,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: active ? BoxHomeTokens.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          boxShadow: active ? BoxHomeTokens.cardShadow : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: active
                      ? BoxHomeTokens.slate900
                      : BoxHomeTokens.slate600,
                ),
              ),
            ),
            const SizedBox(width: 7),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
              decoration: BoxDecoration(
                color: active
                    ? BoxHomeTokens.amber100
                    : BoxHomeTokens.slate200,
                borderRadius: BorderRadius.circular(BoxHomeTokens.radiusPill),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: active
                      ? BoxHomeTokens.amber700
                      : BoxHomeTokens.slate700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AlmacenEntityCard extends StatelessWidget {
  const _AlmacenEntityCard({
    required this.controller,
    required this.almacen,
  });

  final BoxHomeController controller;
  final AlmacenRecord almacen;

  Future<void> _showContextMenu(
    BuildContext context,
    Offset globalPosition,
    bool hasPhoto,
  ) async {
    final overlay =
        Overlay.maybeOf(context)?.context.findRenderObject() as RenderBox?;
    if (overlay == null) return;
    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        globalPosition & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      items: [
        const PopupMenuItem(
          value: 'open',
          child: Text('Abrir almacén (Ver cajas)'),
        ),
        PopupMenuItem(
          value: 'copy_id',
          child: Text('Copiar #${almacen.idAlmacen} · ${almacen.ubicacion}'),
        ),
        if (hasPhoto)
          const PopupMenuItem(
            value: 'photo',
            child: Text('Ver foto'),
          ),
        const PopupMenuItem(
          value: 'edit',
          child: Text('Editar almacén'),
        ),
      ],
    );
    if (!context.mounted || selected == null) return;
    switch (selected) {
      case 'open':
        controller.navigate(
          BoxHomeView.almacenDetail,
          idAlmacen: almacen.idAlmacen,
        );
      case 'copy_id':
        await Clipboard.setData(
          ClipboardData(
            text: 'Almacén #${almacen.idAlmacen} · ${almacen.ubicacion}',
          ),
        );
        controller.showToast('Referencia de almacén copiada.');
      case 'photo':
        await showPhotoGalleryModal(
          context,
          controller,
          photoIds: almacen.fotos,
          entityTitle: almacen.ubicacion,
        );
      case 'edit':
        await showAlmacenModal(context, controller, existing: almacen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final boxCount =
        controller.db?.countActiveBoxesInAlmacen(almacen.idAlmacen) ?? 0;
    final itemCount =
        controller.db?.countActiveItemsInAlmacen(almacen.idAlmacen) ?? 0;
    final hasPhoto = almacen.fotos.isNotEmpty;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (ev) {
        if ((ev.buttons & kMiddleMouseButton) != 0) {
          controller.navigate(
            BoxHomeView.almacenDetail,
            idAlmacen: almacen.idAlmacen,
          );
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onSecondaryTapDown: (details) =>
            _showContextMenu(context, details.globalPosition, hasPhoto),
        child: BoxHomeCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BoxHomePill(
                      text: 'Almacén #${almacen.idAlmacen}',
                      tone: BoxHomePillTone.id,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      almacen.ubicacion,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        color: BoxHomeTokens.slate900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      (almacen.descripcion ?? '').trim().isNotEmpty
                          ? almacen.descripcion!
                          : 'Sin descripción registrada.',
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: BoxHomeTokens.slate600,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  BoxHomePill(
                    text: '$boxCount ${boxCount == 1 ? 'caja' : 'cajas'}',
                  ),
                  BoxHomePill(
                    text:
                        '$itemCount ${itemCount == 1 ? 'artículo' : 'artículos'}',
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1, color: BoxHomeTokens.slate200),
              const SizedBox(height: 10),
              // Fila 1: Ver cajas → + Ver foto
              Row(
                children: [
                  Expanded(
                    child: BoxHomeButton(
                      label: 'Ver cajas →',
                      small: true,
                      expandWidth: true,
                      variant: BoxHomeButtonVariant.dark,
                      onPressed: () => controller.navigate(
                        BoxHomeView.almacenDetail,
                        idAlmacen: almacen.idAlmacen,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: BoxHomeButton(
                      label: 'Ver foto',
                      small: true,
                      expandWidth: true,
                      leadingIcon: Icons.image_outlined,
                      tooltip: hasPhoto ? null : 'Este almacén no tiene foto',
                      onPressed: hasPhoto
                          ? () => showPhotoGalleryModal(
                              context,
                              controller,
                              photoIds: almacen.fotos,
                              entityTitle: almacen.ubicacion,
                            )
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Fila 2: Editar + Ícono Papelera
              Row(
                children: [
                  Expanded(
                    child: BoxHomeButton(
                      label: 'Editar',
                      small: true,
                      expandWidth: true,
                      onPressed: () => showAlmacenModal(
                        context,
                        controller,
                        existing: almacen,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  BoxHomeTrashIconButton(
                    tooltip: 'Enviar almacén a papelera',
                    onPressed: () =>
                        controller.archiveAlmacen(almacen.idAlmacen),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CatalogoSection extends StatelessWidget {
  const _CatalogoSection({
    required this.controller,
    required this.catalogo,
    required this.isMobile,
  });

  final BoxHomeController controller;
  final List<CatalogoRecord> catalogo;
  final bool isMobile;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            Text(
              'Artículos reutilizables (${catalogo.length})',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            BoxHomeButton(
              label: '+ Nuevo en catálogo',
              small: true,
              variant: BoxHomeButtonVariant.primary,
              onPressed: () => showCatalogoModal(context, controller),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (catalogo.isEmpty)
          const BoxHomeCard(
            child: Text(
              'Todavía no tenés artículos en tu catálogo. Podés crear uno con "+ Nuevo en catálogo" o marcar "Guardar en el catálogo" al cargar un objeto en una caja.',
              style: TextStyle(color: BoxHomeTokens.slate500),
            ),
          )
        else
          ResponsiveCardGrid(
            isMobile: isMobile,
            children: [
              for (final cat in catalogo)
                Builder(
                  builder: (ctx) {
                    final usage =
                        controller.db?.getCatalogoUsage(cat.idCatalogo) ??
                        const CatalogUsageSummary(
                          itemsCount: 0,
                          totalUnits: 0,
                          hasCountedItems: false,
                          boxes: [],
                        );
                    return BoxHomeCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const BoxHomePill(
                                  text: 'Catálogo',
                                  tone: BoxHomePillTone.sky,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  cat.nombre,
                                  style: const TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  (cat.descripcion ?? '').trim().isNotEmpty
                                      ? cat.descripcion!
                                      : 'Sin descripción base.',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    color: BoxHomeTokens.slate600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: BoxHomePill(
                              text: usage.formatLabel(),
                              tone: usage.itemsCount > 0
                                  ? BoxHomePillTone.id
                                  : BoxHomePillTone.slate,
                            ),
                          ),
                          if (usage.boxes.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final m in usage.boxes)
                                  InkWell(
                                    onTap: () => controller.navigate(
                                      BoxHomeView.cajaDetail,
                                      idCaja: m.caja.idCaja,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: BoxHomeTokens.slate50,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: BoxHomeTokens.slate200,
                                        ),
                                      ),
                                      child: Text(
                                        '#${m.caja.idCaja} ${m.caja.nombre}${m.item.mostrarCantidad ? ' · ${m.item.cantidad} u.' : ''}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: BoxHomeTokens.slate700,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 12),
                          const Divider(height: 1, color: BoxHomeTokens.slate200),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              BoxHomeButton(
                                label: 'Editar',
                                small: true,
                                onPressed: () => showCatalogoModal(
                                  ctx,
                                  controller,
                                  existing: cat,
                                ),
                              ),
                              BoxHomeButton(
                                label: 'Papelera',
                                small: true,
                                variant: BoxHomeButtonVariant.dangerOutline,
                                onPressed: () =>
                                    controller.archiveCatalogo(cat.idCatalogo),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
      ],
    );
  }
}

/// Detalle de Almacén (`viewAlmacenDetail` en `prototipo/js/app.js`).
class AlmacenDetailView extends StatelessWidget {
  const AlmacenDetailView({
    super.key,
    required this.controller,
    required this.isMobile,
  });

  final BoxHomeController controller;
  final bool isMobile;

  @override
  Widget build(BuildContext context) {
    final alm = controller.db?.getAlmacenById(controller.selectedAlmacenId);
    if (alm == null) {
      return const BoxHomeCard(child: Text('Almacén no encontrado.'));
    }

    final allBoxes =
        controller.db?.getActiveCajas(idAlmacen: alm.idAlmacen) ?? const [];
    final findQ = stripDiacritics(controller.inlineFindQuery);
    final boxes = (controller.inlineFindOpen && findQ.isNotEmpty)
        ? allBoxes
              .where(
                (b) =>
                    stripDiacritics(b.nombre).contains(findQ) ||
                    stripDiacritics(b.descripcion ?? '').contains(findQ) ||
                    '#${b.idCaja}'.contains(findQ) ||
                    '${b.idCaja}'.contains(findQ),
              )
              .toList(growable: false)
        : allBoxes;
    final totalItems =
        controller.db?.countActiveItemsInAlmacen(alm.idAlmacen) ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (controller.inlineFindOpen)
          BrowserFindBar(
            controller: controller,
            matchCount: boxes.length,
            totalCount: allBoxes.length,
            hintText: 'Filtrar cajas en este almacén (#ID, nombre, notas)...',
          ),
        // Breadcrumb
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          children: [
            InkWell(
              onTap: () => controller.navigate(BoxHomeView.almacenes),
              borderRadius: BorderRadius.circular(6),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text(
                  'Almacenes',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: BoxHomeTokens.amber700,
                  ),
                ),
              ),
            ),
            const Text('/', style: TextStyle(color: BoxHomeTokens.slate400)),
            Text(
              alm.ubicacion,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: BoxHomeTokens.slate700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Hero del Almacén (.detail-hero)
        Container(
          decoration: BoxDecoration(
            color: BoxHomeTokens.surface,
            borderRadius: BorderRadius.circular(BoxHomeTokens.radiusLg),
            border: Border.all(color: BoxHomeTokens.slate300, width: 1.5),
            boxShadow: BoxHomeTokens.heroShadow,
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: BoxHomeTokens.slate50,
                  borderRadius: BorderRadius.circular(BoxHomeTokens.radiusMd),
                  border: Border.all(color: BoxHomeTokens.slate200),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BoxHomePill(
                      text: 'Almacén #${alm.idAlmacen}',
                      tone: BoxHomePillTone.id,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      alm.ubicacion,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        color: BoxHomeTokens.slate900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      (alm.descripcion ?? '').trim().isNotEmpty
                          ? alm.descripcion!
                          : 'Sin descripción.',
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: BoxHomeTokens.slate600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        BoxHomePill(
                          text:
                              '${allBoxes.length} ${allBoxes.length == 1 ? 'caja' : 'cajas'}',
                        ),
                        BoxHomePill(
                          text:
                              '$totalItems ${totalItems == 1 ? 'artículo' : 'artículos'}',
                        ),
                        BoxHomePill(
                          text: 'Creado: ${formatShortDateIso(alm.fechaAlta)}',
                        ),
                        BoxHomePill(
                          text:
                              'Editado: ${formatShortDateIso(alm.fechaModificacion)}',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Divider(height: 1, color: BoxHomeTokens.slate200),
              const SizedBox(height: 10),
              Row(
                children: [
                  if (alm.fotos.isNotEmpty) ...[
                    BoxHomeButton(
                      label: 'Ver foto',
                      small: true,
                      leadingIcon: Icons.image_outlined,
                      onPressed: () => showPhotoGalleryModal(
                        context,
                        controller,
                        photoIds: alm.fotos,
                        entityTitle: alm.ubicacion,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  BoxHomeButton(
                    label: 'Editar',
                    small: true,
                    onPressed: () =>
                        showAlmacenModal(context, controller, existing: alm),
                  ),
                  const Spacer(),
                  BoxHomeButton(
                    label: 'Papelera',
                    small: true,
                    variant: BoxHomeButtonVariant.dangerOutline,
                    onPressed: () async {
                      final ok = await controller.archiveAlmacen(alm.idAlmacen);
                      if (ok) controller.navigate(BoxHomeView.almacenes);
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Barra de sección Cajas
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            Text(
              'Cajas en este espacio (${boxes.length})',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            BoxHomeButton(
              label: '+ Nueva Caja',
              small: true,
              variant: BoxHomeButtonVariant.primary,
              onPressed: () => showCajaModal(
                context,
                controller,
                defaultAlmacenId: alm.idAlmacen,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        if (boxes.isEmpty)
          BoxHomeCard(
            child: Text(
              allBoxes.isEmpty
                  ? 'Este almacén aún no tiene cajas activas. Creá la primera con el botón "+ Nueva Caja".'
                  : 'Ninguna caja coincide con el filtro "${controller.inlineFindQuery}".',
              style: const TextStyle(color: BoxHomeTokens.slate500),
            ),
          )
        else
          ResponsiveCardGrid(
            isMobile: isMobile,
            children: [
              for (final box in boxes)
                _CajaEntityCard(controller: controller, box: box),
            ],
          ),
      ],
    );
  }
}

class _CajaEntityCard extends StatelessWidget {
  const _CajaEntityCard({
    required this.controller,
    required this.box,
  });

  final BoxHomeController controller;
  final CajaRecord box;

  Future<void> _showCajaContextMenu(
    BuildContext context,
    Offset globalPosition,
    bool hasPhoto,
  ) async {
    final overlay =
        Overlay.maybeOf(context)?.context.findRenderObject() as RenderBox?;
    if (overlay == null) return;
    final deepLink = 'boxhome://caja/${box.idCaja}';
    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        globalPosition & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      items: [
        const PopupMenuItem(
          value: 'open',
          child: Text('Abrir caja'),
        ),
        PopupMenuItem(
          value: 'copy_link',
          child: Text('Copiar enlace $deepLink'),
        ),
        PopupMenuItem(
          value: 'copy_id',
          child: Text('Copiar #ID (#${box.idCaja})'),
        ),
        if (hasPhoto)
          const PopupMenuItem(
            value: 'photo',
            child: Text('Ver foto'),
          ),
        const PopupMenuItem(
          value: 'pdf',
          child: Text('Generar etiqueta PDF'),
        ),
      ],
    );
    if (!context.mounted || selected == null) return;
    switch (selected) {
      case 'open':
        controller.navigate(BoxHomeView.cajaDetail, idCaja: box.idCaja);
      case 'copy_link':
        await Clipboard.setData(ClipboardData(text: deepLink));
        controller.showToast('Enlace $deepLink copiado.');
      case 'copy_id':
        await Clipboard.setData(ClipboardData(text: '#${box.idCaja}'));
        controller.showToast('Copiado #${box.idCaja}.');
      case 'photo':
        await showPhotoGalleryModal(
          context,
          controller,
          photoIds: box.fotos,
          entityTitle: 'Caja #${box.idCaja} · ${box.nombre}',
        );
      case 'pdf':
        controller.openSingleBoxPdfPreview(box.idCaja);
    }
  }

  @override
  Widget build(BuildContext context) {
    final itemsCount =
        controller.db?.getActiveItemsInCaja(box.idCaja).length ?? 0;
    final hasPhoto = box.fotos.isNotEmpty;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (ev) {
        if ((ev.buttons & kMiddleMouseButton) != 0) {
          controller.navigate(BoxHomeView.cajaDetail, idCaja: box.idCaja);
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onSecondaryTapDown: (details) =>
            _showCajaContextMenu(context, details.globalPosition, hasPhoto),
        child: BoxHomeCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          BoxHomePill(
                            text: '#${box.idCaja}',
                            tone: BoxHomePillTone.id,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            box.nombre,
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            (box.descripcion ?? '').trim().isNotEmpty
                                ? box.descripcion!
                                : 'Sin notas.',
                            style: const TextStyle(
                              fontSize: 13.5,
                              color: BoxHomeTokens.slate600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      width: 52,
                      height: 52,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: BoxHomeTokens.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: BoxHomeTokens.slate200),
                      ),
                      child: BoxHomeQrView(
                        data: 'boxhome://caja/${box.idCaja}',
                        size: 42,
                        marginModules: 1,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: BoxHomePill(
                  text:
                      '$itemsCount ${itemsCount == 1 ? 'artículo' : 'artículos'}',
                ),
              ),
              const SizedBox(height: 12),
              const Divider(height: 1, color: BoxHomeTokens.slate200),
              const SizedBox(height: 10),
              // Fila 1: Abrir caja → + Ver foto
              Row(
                children: [
                  Expanded(
                    child: BoxHomeButton(
                      label: 'Abrir caja →',
                      small: true,
                      expandWidth: true,
                      variant: BoxHomeButtonVariant.dark,
                      onPressed: () => controller.navigate(
                        BoxHomeView.cajaDetail,
                        idCaja: box.idCaja,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: BoxHomeButton(
                      label: 'Ver foto',
                      small: true,
                      expandWidth: true,
                      leadingIcon: Icons.image_outlined,
                      tooltip: hasPhoto ? null : 'Esta caja no tiene foto',
                      onPressed: hasPhoto
                          ? () => showPhotoGalleryModal(
                              context,
                              controller,
                              photoIds: box.fotos,
                              entityTitle:
                                  'Caja #${box.idCaja} · ${box.nombre}',
                            )
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Fila 2: Editar / Mover + Etiqueta PDF + Ícono Papelera
              Row(
                children: [
                  Expanded(
                    child: BoxHomeButton(
                      label: 'Editar / Mover',
                      small: true,
                      expandWidth: true,
                      onPressed: () =>
                          showCajaModal(context, controller, existing: box),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: BoxHomeButton(
                      label: 'Etiqueta PDF',
                      small: true,
                      expandWidth: true,
                      onPressed: () =>
                          controller.openSingleBoxPdfPreview(box.idCaja),
                    ),
                  ),
                  const SizedBox(width: 6),
                  BoxHomeTrashIconButton(
                    tooltip: 'Enviar caja a papelera',
                    onPressed: () => controller.archiveCaja(box.idCaja),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ficha de Caja (`viewCajaDetail` en `prototipo/js/app.js`).
class CajaDetailView extends StatelessWidget {
  const CajaDetailView({
    super.key,
    required this.controller,
    required this.isMobile,
  });

  final BoxHomeController controller;
  final bool isMobile;

  @override
  Widget build(BuildContext context) {
    final box = controller.db?.getCajaById(controller.selectedCajaId);
    if (box == null) {
      return const BoxHomeCard(child: Text('Caja no encontrada.'));
    }

    final alm = controller.db?.getAlmacenById(box.idAlmacen);
    final allItems = controller.db?.getActiveItemsInCaja(box.idCaja) ?? const [];
    final findQ = stripDiacritics(controller.inlineFindQuery);
    final items = (controller.inlineFindOpen && findQ.isNotEmpty)
        ? allItems
              .where(
                (it) =>
                    stripDiacritics(it.nombre).contains(findQ) ||
                    stripDiacritics(it.descripcion ?? '').contains(findQ),
              )
              .toList(growable: false)
        : allItems;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (controller.inlineFindOpen)
          BrowserFindBar(
            controller: controller,
            matchCount: items.length,
            totalCount: allItems.length,
            hintText: 'Filtrar artículos dentro de esta caja...',
          ),
        // Breadcrumb
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          children: [
            InkWell(
              onTap: () => controller.navigate(BoxHomeView.almacenes),
              borderRadius: BorderRadius.circular(6),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text(
                  'Almacenes',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: BoxHomeTokens.amber700,
                  ),
                ),
              ),
            ),
            const Text('/', style: TextStyle(color: BoxHomeTokens.slate400)),
            if (alm != null) ...[
              InkWell(
                onTap: () => controller.navigate(
                  BoxHomeView.almacenDetail,
                  idAlmacen: alm.idAlmacen,
                ),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: Text(
                    alm.ubicacion,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: BoxHomeTokens.amber700,
                    ),
                  ),
                ),
              ),
              const Text('/', style: TextStyle(color: BoxHomeTokens.slate400)),
            ],
            Text(
              'Caja #${box.idCaja}',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: BoxHomeTokens.slate700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Banner si la caja está en papelera
        if (!box.isActive)
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: BoxHomeTokens.red50,
              borderRadius: BorderRadius.circular(BoxHomeTokens.radiusMd),
              border: Border.all(color: BoxHomeTokens.red300),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Esta caja está en la Papelera',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: BoxHomeTokens.red700,
                      ),
                    ),
                    Text(
                      'Enviada el ${formatShortDateIso(box.fechaBaja)}. Restaurála en un toque para que vuelva al inventario.',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: BoxHomeTokens.red700,
                      ),
                    ),
                  ],
                ),
                BoxHomeButton(
                  label: 'Restaurar caja ahora',
                  small: true,
                  variant: BoxHomeButtonVariant.emerald,
                  onPressed: () => controller.restoreEntity('caja', box.idCaja),
                ),
              ],
            ),
          ),

        // Box Hero (.box-hero)
        Container(
          decoration: BoxDecoration(
            color: BoxHomeTokens.surface,
            borderRadius: BorderRadius.circular(BoxHomeTokens.radiusLg),
            border: Border.all(color: BoxHomeTokens.slate300, width: 1.5),
            boxShadow: BoxHomeTokens.heroShadow,
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: BoxHomeTokens.slate50,
                  borderRadius: BorderRadius.circular(BoxHomeTokens.radiusMd),
                  border: Border.all(color: BoxHomeTokens.slate200),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: isMobile
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _BoxHeroInfo(box: box, alm: alm),
                          const SizedBox(height: 14),
                          Center(child: _BoxHeroQrBadge(idCaja: box.idCaja)),
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(child: _BoxHeroInfo(box: box, alm: alm)),
                          const SizedBox(width: 18),
                          _BoxHeroQrBadge(idCaja: box.idCaja),
                        ],
                      ),
              ),
              const SizedBox(height: 14),
              const Divider(height: 1, color: BoxHomeTokens.slate200),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  BoxHomeButton(
                    label: '+ Agregar objeto',
                    small: true,
                    variant: BoxHomeButtonVariant.primary,
                    onPressed: () =>
                        showItemModal(context, controller, idCaja: box.idCaja),
                  ),
                  BoxHomeButton(
                    label: 'Etiqueta PDF',
                    small: true,
                    onPressed: () =>
                        controller.openSingleBoxPdfPreview(box.idCaja),
                  ),
                  BoxHomeButton(
                    label: 'Editar / Mover',
                    small: true,
                    onPressed: () =>
                        showCajaModal(context, controller, existing: box),
                  ),
                  if (box.fotos.isNotEmpty)
                    BoxHomeButton(
                      label: 'Ver foto',
                      small: true,
                      leadingIcon: Icons.image_outlined,
                      onPressed: () => showPhotoGalleryModal(
                        context,
                        controller,
                        photoIds: box.fotos,
                        entityTitle: 'Caja #${box.idCaja} · ${box.nombre}',
                      ),
                    ),
                  if (box.isActive)
                    BoxHomeButton(
                      label: 'Papelera',
                      small: true,
                      variant: BoxHomeButtonVariant.dangerOutline,
                      onPressed: () async {
                        final returnAlm = box.idAlmacen;
                        final ok = await controller.archiveCaja(box.idCaja);
                        if (ok) {
                          controller.navigate(
                            BoxHomeView.almacenDetail,
                            idAlmacen: returnAlm,
                          );
                        }
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        Text(
          'Contenido de la caja (${items.length} ${items.length == 1 ? 'artículo' : 'artículos'})',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 14),

        if (items.isEmpty)
          BoxHomeCard(
            child: Text(
              allItems.isEmpty
                  ? 'Esta caja todavía no tiene objetos cargados. Tocá "+ Agregar objeto" para empezar.'
                  : 'Ningún objeto coincide con el filtro "${controller.inlineFindQuery}".',
              style: const TextStyle(color: BoxHomeTokens.slate500),
            ),
          )
        else
          Column(
            children: [
              for (final it in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _CajaItemRow(
                    controller: controller,
                    item: it,
                    isMobile: isMobile,
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _BoxHeroInfo extends StatelessWidget {
  const _BoxHeroInfo({required this.box, required this.alm});

  final CajaRecord box;
  final AlmacenRecord? alm;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            BoxHomePill(text: '#${box.idCaja}', tone: BoxHomePillTone.id),
            if (alm != null) BoxHomePill(text: alm!.ubicacion),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          box.nombre,
          style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          (box.descripcion ?? '').trim().isNotEmpty
              ? box.descripcion!
              : 'Sin descripción física.',
          style: const TextStyle(fontSize: 13.5, color: BoxHomeTokens.slate600),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            BoxHomePill(text: 'Creada: ${formatShortDateIso(box.fechaAlta)}'),
            BoxHomePill(
              text: 'Actualizada: ${formatShortDateIso(box.fechaModificacion)}',
            ),
          ],
        ),
      ],
    );
  }
}

class _BoxHeroQrBadge extends StatelessWidget {
  const _BoxHeroQrBadge({required this.idCaja});

  final int idCaja;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: BoxHomeTokens.slate50,
        borderRadius: BorderRadius.circular(BoxHomeTokens.radiusMd),
        border: Border.all(color: BoxHomeTokens.slate200),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BoxHomeQrView(data: 'boxhome://caja/$idCaja', size: 118),
          const SizedBox(height: 6),
          Text(
            'Caja #$idCaja',
            style: const TextStyle(
              fontFamily: BoxHomeTokens.fontMono,
              fontSize: 12,
              color: BoxHomeTokens.slate500,
            ),
          ),
        ],
      ),
    );
  }
}

class _CajaItemRow extends StatelessWidget {
  const _CajaItemRow({
    required this.controller,
    required this.item,
    required this.isMobile,
  });

  final BoxHomeController controller;
  final ProductoXCajaRecord item;
  final bool isMobile;

  @override
  Widget build(BuildContext context) {
    final catEntry = item.idCatalogo != null
        ? controller.db?.getCatalogoById(item.idCatalogo!)
        : null;
    final catUsage = (catEntry != null && catEntry.isActive)
        ? controller.db?.getCatalogoUsage(catEntry.idCatalogo)
        : null;

    final actionsWidget = Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        BoxHomeButton(
          label: 'Mover',
          small: true,
          onPressed: () => showMoveItemModal(context, controller, item),
        ),
        BoxHomeButton(
          label: 'Editar',
          small: true,
          onPressed: () => showItemModal(
            context,
            controller,
            idCaja: item.idCaja,
            existing: item,
          ),
        ),
        BoxHomeTrashIconButton(
          tooltip: 'Enviar a papelera',
          onPressed: () => controller.archiveItem(item.idProductoXCaja),
        ),
      ],
    );

    final qtyStepper = item.mostrarCantidad
        ? Container(
            height: 34,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: BoxHomeTokens.slate100,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: BoxHomeTokens.slate200),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _QtyStepperBtn(
                  label: '−',
                  onTap: () =>
                      controller.adjustItemQty(item.idProductoXCaja, -1),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 58),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      '${item.cantidad} unid.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                _QtyStepperBtn(
                  label: '+',
                  onTap: () =>
                      controller.adjustItemQty(item.idProductoXCaja, 1),
                ),
              ],
            ),
          )
        : null;

    void openItemPhotos() {
      showPhotoGalleryModal(
        context,
        controller,
        photoIds: item.fotos,
        entityTitle: item.nombre,
      );
    }

    final expandPhotoBtn = item.fotos.isNotEmpty
        ? BoxHomeButton(
            label: item.fotos.length > 1
                ? 'Expandir fotos (${item.fotos.length})'
                : 'Expandir foto',
            small: true,
            leadingIcon: Icons.open_in_full_rounded,
            onPressed: openItemPhotos,
          )
        : null;

    final extrasWidget = (expandPhotoBtn != null || qtyStepper != null)
        ? Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ?expandPhotoBtn,
              ?qtyStepper,
            ],
          )
        : null;

    final leadSection = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ItemCoverPhotoThumb(
          controller: controller,
          photoIds: item.fotos,
          onOpenGallery: openItemPhotos,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    item.nombre,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15.5,
                      color: BoxHomeTokens.slate900,
                    ),
                  ),
                  if (catEntry != null && catEntry.isActive && catUsage != null)
                    BoxHomePill(
                      text: catUsage.boxes.length > 1
                          ? 'Catálogo · en ${catUsage.boxes.length} cajas (${catUsage.totalUnits} unid.)'
                          : 'En catálogo reutilizable',
                      tone: BoxHomePillTone.sky,
                      onTap: () => showCatalogDetailModal(
                        context,
                        controller,
                        catEntry,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                (item.descripcion ?? '').trim().isNotEmpty
                    ? item.descripcion!
                    : 'Sin notas adicionales.',
                style: const TextStyle(
                  fontSize: 13.5,
                  color: BoxHomeTokens.slate600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Actualizado: ${formatShortDateIso(item.fechaModificacion)}',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: BoxHomeTokens.slate500,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      decoration: BoxDecoration(
        color: BoxHomeTokens.surface,
        borderRadius: BorderRadius.circular(BoxHomeTokens.radiusMd),
        border: Border.all(color: BoxHomeTokens.slate200),
      ),
      child: isMobile
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                leadSection,
                const SizedBox(height: 12),
                // En móvil: acciones primero y extras abajo (fiel a styles.css)
                actionsWidget,
                if (extrasWidget != null) ...[
                  const SizedBox(height: 8),
                  extrasWidget,
                ],
              ],
            )
          : Row(
              children: [
                Expanded(child: leadSection),
                const SizedBox(width: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ?extrasWidget,
                    actionsWidget,
                  ],
                ),
              ],
            ),
    );
  }
}

class _QtyStepperBtn extends StatelessWidget {
  const _QtyStepperBtn({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: BoxHomeTokens.surface,
          borderRadius: BorderRadius.circular(6),
          boxShadow: const [
            BoxShadow(
              color: Color(0x140F172A),
              blurRadius: 2,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 15,
            color: BoxHomeTokens.slate800,
          ),
        ),
      ),
    );
  }
}
