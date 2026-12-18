import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme/boxhome_tokens.dart';
import '../core/updates/update_checker.dart';
import '../data/local/schema_sql.dart';
import '../state/boxhome_controller.dart';
import 'modals/inventory_modals.dart';
import 'views/almacenes_views.dart';
import 'views/onboarding_view.dart';
import 'views/secondary_views.dart';
import 'widgets/boxhome_primitives.dart';
import 'widgets/browser_ux_widgets.dart';
import 'widgets/guard_overlays.dart';

class _NavItemSpec {
  const _NavItemSpec({
    required this.view,
    required this.label,
    required this.mobileLabel,
    required this.icon,
    this.badge,
  });

  final BoxHomeView view;
  final String label;
  final String mobileLabel;
  final IconData icon;
  final int? badge;
}

/// Shell principal de BoxHome:
/// - Sidebar fija de `264px` en escritorio (`> 860px`) con logotipo y pie `Sitio web`.
/// - Header superior con isotipo móvil, título/subtítulo dinámicos y `sync-pill`.
/// - Barra inferior en vista móvil (`<= 860px`).
/// - Guardas modales bloqueantes para conectividad (`RNF-04`) y `PRAGMA user_version`.
class BoxHomeShell extends StatefulWidget {
  const BoxHomeShell({
    super.key,
    required this.controller,
    this.navigatorKey,
  });

  final BoxHomeController controller;
  final GlobalKey<NavigatorState>? navigatorKey;

  @override
  State<BoxHomeShell> createState() => _BoxHomeShellState();
}

class _BoxHomeShellState extends State<BoxHomeShell> {
  late final GlobalKey<NavigatorState> _fallbackNavigatorKey =
      GlobalKey<NavigatorState>();
  final ScrollController _mainScrollController = ScrollController();
  bool _inviteDialogOpen = false;
  bool _firstInventoryDialogOpen = false;
  String? _shownInviteFolderId;

  BoxHomeController get controller => widget.controller;
  GlobalKey<NavigatorState> get _effectiveNavigatorKey =>
      widget.navigatorKey ?? _fallbackNavigatorKey;

  @override
  void initState() {
    super.initState();
    _attachScrollBridge(widget.controller);
    _mainScrollController.addListener(_onMainScroll);
  }

  @override
  void didUpdateWidget(covariant BoxHomeShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.attachScrollOffsetReader(null);
      _attachScrollBridge(widget.controller);
    }
  }

  void _attachScrollBridge(BoxHomeController ctrl) {
    ctrl.attachScrollOffsetReader(
      () => _mainScrollController.hasClients
          ? _mainScrollController.offset
          : 0.0,
    );
  }

  void _onMainScroll() {
    if (_mainScrollController.hasClients) {
      controller.history.recordCurrentScrollOffset(
        _mainScrollController.offset,
      );
    }
  }

  void _maybeRestorePendingScroll() {
    final targetOffset = controller.consumePendingScrollRestoreOffset();
    if (targetOffset == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_mainScrollController.hasClients) return;
      final maxExt = _mainScrollController.position.maxScrollExtent;
      final clamped = targetOffset.clamp(0.0, maxExt);
      if ((_mainScrollController.offset - clamped).abs() > 0.5) {
        _mainScrollController.jumpTo(clamped);
      }
    });
  }

  @override
  void dispose() {
    widget.controller.attachScrollOffsetReader(null);
    _mainScrollController.removeListener(_onMainScroll);
    _mainScrollController.dispose();
    super.dispose();
  }

  void _maybePresentPendingInviteDialog() {
    final pendingFolderId = controller.pendingInviteModalFolderId;
    if (pendingFolderId == null ||
        _inviteDialogOpen ||
        _shownInviteFolderId == pendingFolderId) {
      return;
    }
    _shownInviteFolderId = pendingFolderId;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _inviteDialogOpen) return;
      final currentFolderId = controller.pendingInviteModalFolderId;
      if (currentFolderId == null) {
        _shownInviteFolderId = null;
        return;
      }
      _inviteDialogOpen = true;
      try {
        await showSharedFolderInviteModal(context, controller, currentFolderId);
      } finally {
        _inviteDialogOpen = false;
        _shownInviteFolderId = null;
      }
    });
  }

  void _maybePresentFirstInventoryDialog() {
    if (!controller.needsFirstInventoryChoice ||
        _firstInventoryDialogOpen ||
        _inviteDialogOpen) {
      return;
    }
    _firstInventoryDialogOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !controller.needsFirstInventoryChoice) {
        _firstInventoryDialogOpen = false;
        return;
      }
      try {
        await showFirstInventoryChoiceModal(context, controller);
      } finally {
        _firstInventoryDialogOpen = false;
      }
    });
  }

  bool _isNavActive(BoxHomeView itemView) {
    if (itemView == BoxHomeView.almacenes) {
      return controller.view == BoxHomeView.almacenes ||
          controller.view == BoxHomeView.almacenDetail ||
          controller.view == BoxHomeView.cajaDetail;
    }
    return controller.view == itemView;
  }

  ({String title, String subtitle}) _computeHeaderMeta() {
    switch (controller.view) {
      case BoxHomeView.almacenes:
        return (
          title: 'Almacenes del Hogar',
          subtitle: 'Espacios físicos de tu casa',
        );
      case BoxHomeView.almacenDetail:
        final alm = controller.db?.getAlmacenById(controller.selectedAlmacenId);
        return (
          title: alm?.ubicacion ?? 'Almacén',
          subtitle: 'Cajas guardadas en este espacio',
        );
      case BoxHomeView.cajaDetail:
        final box = controller.db?.getCajaById(controller.selectedCajaId);
        final parent = box != null
            ? controller.db?.getAlmacenById(box.idAlmacen)
            : null;
        return (
          title: box != null
              ? 'Caja #${box.idCaja} · ${box.nombre}'
              : 'Ficha de Caja',
          subtitle: parent != null
              ? 'Ubicada en ${parent.ubicacion}'
              : 'Contenido y cantidades',
        );
      case BoxHomeView.qrScanner:
        return (
          title: 'Escáner QR y Acceso Manual',
          subtitle: 'Escaneá la etiqueta de una caja o ingresá su número',
        );
      case BoxHomeView.pdfLabels:
        return (
          title: 'Etiquetas PDF',
          subtitle: 'Imprimí etiquetas en A4, Carta o rollo térmico portátil',
        );
      case BoxHomeView.trash:
        return (
          title: 'Papelera',
          subtitle: 'Restaurá elementos o eliminalos definitivamente',
        );
      case BoxHomeView.settings:
        return (
          title: 'Compartir y Ajustes',
          subtitle: 'Invitá a tu casa y gestioná tu carpeta de Google Drive',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        if (controller.isOnline && !controller.isVersionBlocked) {
          _maybePresentPendingInviteDialog();
          _maybePresentFirstInventoryDialog();
        }
        _maybeRestorePendingScroll();
        final width = MediaQuery.sizeOf(context).width;
        final isMobile = width <= BoxHomeTokens.mobileBreakpoint;
        final trashCount = controller.archivedEntities.totalCount;

        final navItems = [
          _NavItemSpec(
            view: BoxHomeView.almacenes,
            label: 'Almacenes',
            mobileLabel: 'Inicio',
            icon: Icons.home_outlined,
            badge: controller.activeAlmacenes.length,
          ),
          const _NavItemSpec(
            view: BoxHomeView.qrScanner,
            label: 'Escáner QR / #ID',
            mobileLabel: 'QR',
            icon: Icons.qr_code_scanner_rounded,
          ),
          const _NavItemSpec(
            view: BoxHomeView.pdfLabels,
            label: 'Etiquetas PDF',
            mobileLabel: 'Etiquetas',
            icon: Icons.print_outlined,
          ),
          _NavItemSpec(
            view: BoxHomeView.trash,
            label: 'Papelera',
            mobileLabel: 'Papelera',
            icon: Icons.delete_outline_rounded,
            badge: trashCount > 0 ? trashCount : null,
          ),
          const _NavItemSpec(
            view: BoxHomeView.settings,
            label: 'Compartir y Ajustes',
            mobileLabel: 'Ajustes',
            icon: Icons.settings_outlined,
          ),
        ];

        final meta = _computeHeaderMeta();

        return BrowserInputInterceptor(
          controller: controller,
          navigatorKey: _effectiveNavigatorKey,
          scrollController: _mainScrollController,
          child: Scaffold(
            backgroundColor: BoxHomeTokens.slate50,
            body: SafeArea(
              child: Stack(
                children: [
                  // Contenido principal absorbido si actúa una guarda bloqueante
                  AbsorbPointer(
                    absorbing:
                        !controller.isOnline || controller.isVersionBlocked,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!isMobile)
                          _DesktopSidebar(
                            items: navItems,
                            isActive: _isNavActive,
                            onSelect: controller.navigate,
                          ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _AppHeaderBar(
                                title: meta.title,
                                subtitle: meta.subtitle,
                                isMobile: isMobile,
                                isOnline: controller.isOnline,
                                isSyncing: controller.isSyncing,
                                isUploadingChanges:
                                    controller.isUploadingChanges,
                                uploadProgress: controller.syncUploadProgress,
                                uploadPercent: controller.syncUploadPercent,
                                uploadStage: controller.syncUploadStage,
                                pendingSyncCount: controller.pendingSyncCount,
                                isRemoteLockBusy: controller.remoteLockBusy,
                                isDriveLinked: controller.isDriveFolderLinked,
                                showBrowserToolbar:
                                    controller.showBrowserToolbar,
                                showReloadProgress:
                                    controller.isReloadingView &&
                                    (controller.showBrowserToolbar ||
                                        controller.isForcedReload),
                                canGoBack: controller.canGoBack,
                                canGoForward: controller.canGoForward,
                                onBack: controller.goBack,
                                onForward: controller.goForward,
                                onReload: () => controller.reloadCurrentView(),
                                onSyncTap: controller.toggleSyncDrawer,
                              ),
                              if (controller.isReadOnlyGuest)
                                Container(
                                  width: double.infinity,
                                  padding: EdgeInsets.symmetric(
                                    horizontal: isMobile ? 12 : 22,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: BoxHomeTokens.amber50,
                                    border: Border(
                                      bottom: BorderSide(
                                        color: BoxHomeTokens.amber300,
                                      ),
                                    ),
                                  ),
                                  child: Wrap(
                                    alignment: WrapAlignment.spaceBetween,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    spacing: 10,
                                    runSpacing: 6,
                                    children: [
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.visibility_outlined,
                                            size: 16,
                                            color: BoxHomeTokens.amber700,
                                          ),
                                          SizedBox(width: 7),
                                          Text(
                                            'Modo solo lectura · Sin cuenta Google',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                              color: BoxHomeTokens.amber700,
                                            ),
                                          ),
                                        ],
                                      ),
                                      BoxHomeButton(
                                        label: 'Iniciar sesión para editar',
                                        small: true,
                                        variant: BoxHomeButtonVariant.primary,
                                        onPressed:
                                            controller.signInWithGoogleDrive,
                                      ),
                                    ],
                                  ),
                                ),
                              if (controller.showUpdateBanner)
                                _UpdateAvailableBanner(
                                  controller: controller,
                                  isMobile: isMobile,
                                ),
                              Expanded(
                                child: _PullToReload(
                                  enabled: isMobile,
                                  controller: controller,
                                  child: SingleChildScrollView(
                                    controller: _mainScrollController,
                                    // Deja tirar hacia abajo aunque la vista
                                    // sea más corta que la pantalla.
                                    physics: isMobile
                                        ? const AlwaysScrollableScrollPhysics()
                                        : null,
                                    padding: EdgeInsets.all(isMobile ? 14 : 22),
                                    child: Center(
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: BoxHomeTokens.mainMaxWidth,
                                        ),
                                        child: _buildMainView(isMobile),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              if (isMobile)
                                _MobileBottomNav(
                                  items: navItems,
                                  isActive: _isNavActive,
                                  onSelect: controller.navigate,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  if (controller.syncDrawerOpen)
                    SyncLogDrawerPanel(
                      userVersion: controller.currentLocalUserVersion,
                      binding: controller.driveBinding,
                      entries: controller.syncLog,
                      onClose: () => controller.toggleSyncDrawer(false),
                    ),

                  // Introducción para quien abre BoxHome por primera vez.
                  if (controller.shouldShowOnboarding)
                    OnboardingOverlay(controller: controller),

                  // Guardia RNF-04: Bloqueo obligatorio sin conectividad
                  if (!controller.isOnline)
                    OfflineBlockerOverlay(
                      onRetry: controller.retryConnectivity,
                    ),

                  // Guardia PRAGMA user_version: Protección hacia adelante
                  if (controller.isOnline && controller.isVersionBlocked)
                    VersionBlockerOverlay(
                      foundVersion: controller.unsupportedRemoteVersion!,
                      supportedVersion: kSupportedDbUserVersion,
                      onRecheck: controller.refreshFromDrive,
                      availableAppVersion:
                          controller.availableUpdate?.version.toString(),
                      onDownload: controller.availableUpdate != null
                          ? controller.openUpdateDownload
                          : null,
                    ),

                  if (controller.activeToast != null)
                    BoxHomeToastOverlay(
                      toast: controller.activeToast!,
                      onDismiss: controller.dismissToast,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMainView(bool isMobile) {
    return switch (controller.view) {
      BoxHomeView.almacenes => AlmacenesHomeView(
        controller: controller,
        isMobile: isMobile,
      ),
      BoxHomeView.almacenDetail => AlmacenDetailView(
        controller: controller,
        isMobile: isMobile,
      ),
      BoxHomeView.cajaDetail => CajaDetailView(
        controller: controller,
        isMobile: isMobile,
      ),
      BoxHomeView.qrScanner => QrScannerView(
        controller: controller,
        isMobile: isMobile,
      ),
      BoxHomeView.pdfLabels => PdfLabelsView(
        controller: controller,
        isMobile: isMobile,
      ),
      BoxHomeView.trash => TrashView(controller: controller),
      BoxHomeView.settings => SettingsAndShareView(
        controller: controller,
        isMobile: isMobile,
      ),
    };
  }
}

class _DesktopNavItem extends StatelessWidget {
  const _DesktopNavItem({
    super.key,
    required this.item,
    required this.active,
    required this.hovered,
    required this.onHoverChanged,
    required this.onTap,
  });

  final _NavItemSpec item;
  final bool active;
  final bool hovered;
  final ValueChanged<bool> onHoverChanged;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bgColor = active
        ? BoxHomeTokens.amber50
        : (hovered ? BoxHomeTokens.slate100 : BoxHomeTokens.surface);
    final fgColor = active
        ? BoxHomeTokens.amber700
        : (hovered ? BoxHomeTokens.slate900 : BoxHomeTokens.slate700);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => onHoverChanged(true),
      onExit: (_) => onHoverChanged(false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(10),
          ),
          clipBehavior: Clip.antiAlias,
          child: IntrinsicHeight(
            child: Row(
              children: [
                Container(
                  width: 3,
                  color: active ? BoxHomeTokens.amber600 : bgColor,
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(9, 10, 12, 10),
                    child: Row(
                      children: [
                        Icon(item.icon, size: 18, color: fgColor),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: fgColor,
                            ),
                          ),
                        ),
                        if (item.badge != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? BoxHomeTokens.amber100
                                  : BoxHomeTokens.slate200,
                              borderRadius: BorderRadius.circular(
                                BoxHomeTokens.radiusPill,
                              ),
                            ),
                            child: Text(
                              '${item.badge}',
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
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DesktopSidebar extends StatefulWidget {
  const _DesktopSidebar({
    required this.items,
    required this.isActive,
    required this.onSelect,
  });

  final List<_NavItemSpec> items;
  final bool Function(BoxHomeView view) isActive;
  final void Function(BoxHomeView view) onSelect;

  @override
  State<_DesktopSidebar> createState() => _DesktopSidebarState();
}

class _DesktopSidebarState extends State<_DesktopSidebar> {
  BoxHomeView? _hoveredView;

  void _setHovered(BoxHomeView view, bool isHovering) {
    if (isHovering) {
      if (_hoveredView != view) {
        setState(() => _hoveredView = view);
      }
    } else if (_hoveredView == view) {
      setState(() => _hoveredView = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: BoxHomeTokens.sidebarWidth,
      decoration: BoxDecoration(
        color: BoxHomeTokens.surface,
        border: Border(right: BorderSide(color: BoxHomeTokens.slate200)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SvgPicture.asset(
                BoxHomeTokens.isDark
                    ? 'assets/branding/logo-horizontal-dark.svg'
                    : 'assets/branding/logo-horizontal.svg',
                width: 188,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: MouseRegion(
              onExit: (_) {
                if (_hoveredView != null) {
                  setState(() => _hoveredView = null);
                }
              },
              child: ListView.separated(
                itemCount: widget.items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 4),
                itemBuilder: (_, idx) {
                  final item = widget.items[idx];
                  final active = widget.isActive(item.view);
                  return _DesktopNavItem(
                    key: ValueKey(item.view),
                    item: item,
                    active: active,
                    hovered: !active && _hoveredView == item.view,
                    onHoverChanged: (hovering) =>
                        _setHovered(item.view, hovering),
                    onTap: () => widget.onSelect(item.view),
                  );
                },
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.only(top: 12),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: BoxHomeTokens.slate200)),
            ),
            child: const _SidebarSiteLink(),
          ),
        ],
      ),
    );
  }
}

/// Pie de la sidebar: abre el sitio informativo y de descarga (GitHub Pages).
class _SidebarSiteLink extends StatefulWidget {
  const _SidebarSiteLink();

  @override
  State<_SidebarSiteLink> createState() => _SidebarSiteLinkState();
}

class _SidebarSiteLinkState extends State<_SidebarSiteLink> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final fgColor = _hovered ? BoxHomeTokens.slate900 : BoxHomeTokens.slate700;
    return Tooltip(
      message: kBoxHomeSiteUrl.toString(),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => launchUrl(
            kBoxHomeSiteUrl,
            mode: LaunchMode.externalApplication,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            decoration: BoxDecoration(
              color: _hovered ? BoxHomeTokens.slate100 : BoxHomeTokens.slate50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: BoxHomeTokens.slate300),
            ),
            child: Row(
              children: [
                Icon(Icons.language_rounded, size: 17, color: fgColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Sitio web',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: fgColor,
                    ),
                  ),
                ),
                Icon(Icons.open_in_new_rounded, size: 14, color: fgColor),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AppHeaderBar extends StatelessWidget {
  const _AppHeaderBar({
    required this.title,
    required this.subtitle,
    required this.isMobile,
    required this.isOnline,
    required this.isSyncing,
    required this.isUploadingChanges,
    required this.uploadProgress,
    required this.uploadPercent,
    required this.uploadStage,
    required this.pendingSyncCount,
    required this.isRemoteLockBusy,
    required this.isDriveLinked,
    required this.showBrowserToolbar,
    required this.showReloadProgress,
    required this.canGoBack,
    required this.canGoForward,
    required this.onBack,
    required this.onForward,
    required this.onReload,
    required this.onSyncTap,
  });

  final String title;
  final String subtitle;
  final bool isMobile;
  final bool isOnline;
  final bool isSyncing;
  final bool isUploadingChanges;
  final double? uploadProgress;
  final int uploadPercent;
  final String uploadStage;
  final int pendingSyncCount;
  final bool isRemoteLockBusy;
  final bool isDriveLinked;
  final bool showBrowserToolbar;
  final bool showReloadProgress;
  final bool canGoBack;
  final bool canGoForward;
  final VoidCallback onBack;
  final VoidCallback onForward;
  final VoidCallback onReload;
  final VoidCallback onSyncTap;

  @override
  Widget build(BuildContext context) {
    final hasDeterminateUpload = uploadProgress != null && isOnline;
    final uploadLabel = pendingSyncCount > 1
        ? 'Subiendo ($pendingSyncCount) · $uploadPercent%'
        : 'Subiendo cambios · $uploadPercent%';

    final (pillBg, pillFg, pillBorder, pillText) = !isOnline
        ? (
            BoxHomeTokens.red50,
            BoxHomeTokens.red700,
            BoxHomeTokens.red200,
            'Sin conexión',
          )
        : hasDeterminateUpload
            ? (
                BoxHomeTokens.orange50,
                BoxHomeTokens.orange600,
                BoxHomeTokens.orange200,
                uploadLabel,
              )
            : (isSyncing || isRemoteLockBusy)
                ? (
                    BoxHomeTokens.orange50,
                    BoxHomeTokens.orange600,
                    BoxHomeTokens.orange200,
                    isSyncing
                        ? 'Sincronizando...'
                        : 'Guardando otro dispositivo',
                  )
                : isDriveLinked
                    ? (
                        BoxHomeTokens.emerald50,
                        BoxHomeTokens.emerald700,
                        BoxHomeTokens.emerald200,
                        'Sincronizado',
                      )
                    : (
                        BoxHomeTokens.emerald50,
                        BoxHomeTokens.emerald700,
                        BoxHomeTokens.emerald200,
                        'Sincronizado · Local',
                      );

    return Container(
      decoration: BoxDecoration(
        color: BoxHomeTokens.surface,
        border: Border(bottom: BorderSide(color: BoxHomeTokens.slate200)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isMobile ? 14 : 22,
              vertical: isMobile ? 10 : 12,
            ),
            child: Row(
              children: [
                if (isMobile) ...[
                  SvgPicture.asset(
                    'assets/branding/isotipo.svg',
                    width: 28,
                    height: 28,
                  ),
                  const SizedBox(width: 10),
                ],
                if (showBrowserToolbar) ...[
                  _HeaderNavIconBtn(
                    icon: Icons.arrow_back_rounded,
                    tooltip: 'Atrás (Alt+←)',
                    enabled: canGoBack,
                    onTap: onBack,
                  ),
                  const SizedBox(width: 4),
                  _HeaderNavIconBtn(
                    icon: Icons.arrow_forward_rounded,
                    tooltip: 'Adelante (Alt+→)',
                    enabled: canGoForward,
                    onTap: onForward,
                  ),
                  const SizedBox(width: 4),
                  _HeaderNavIconBtn(
                    icon: Icons.refresh_rounded,
                    tooltip: 'Recargar inventario (F5 / Ctrl+R)',
                    enabled: !isSyncing && isOnline,
                    onTap: onReload,
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: isMobile ? 16.5 : 19,
                          fontWeight: FontWeight.w700,
                          color: BoxHomeTokens.slate900,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: BoxHomeTokens.slate500,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Tooltip(
                  message: hasDeterminateUpload && uploadStage.isNotEmpty
                      ? '$uploadStage ($uploadPercent%) — Monitor técnico'
                      : 'Estado de sincronización y monitor técnico',
                  child: InkWell(
                    onTap: onSyncTap,
                    borderRadius: BorderRadius.circular(
                      BoxHomeTokens.radiusPill,
                    ),
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: isMobile ? 9 : 11,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: pillBg,
                        borderRadius: BorderRadius.circular(
                          BoxHomeTokens.radiusPill,
                        ),
                        border: Border.all(color: pillBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (hasDeterminateUpload)
                            Icon(
                              Icons.cloud_upload_outlined,
                              size: 14,
                              color: pillFg,
                            )
                          else
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: pillFg,
                                shape: BoxShape.circle,
                              ),
                            ),
                          if (!isMobile || hasDeterminateUpload) ...[
                            const SizedBox(width: 6),
                            Text(
                              isMobile ? '$uploadPercent%' : pillText,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: pillFg,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (hasDeterminateUpload)
            LinearProgressIndicator(
              value: uploadProgress,
              minHeight: 3,
              color: BoxHomeTokens.amber600,
              backgroundColor: BoxHomeTokens.amber100,
            )
          else if (showReloadProgress)
            LinearProgressIndicator(
              minHeight: 2,
              color: BoxHomeTokens.amber600,
              backgroundColor: BoxHomeTokens.amber100,
            ),
        ],
      ),
    );
  }
}

class _HeaderNavIconBtn extends StatelessWidget {
  const _HeaderNavIconBtn({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.38,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: 31,
            height: 31,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: BoxHomeTokens.slate50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: BoxHomeTokens.slate200),
            ),
            child: Icon(
              icon,
              size: 16,
              color: BoxHomeTokens.slate700,
            ),
          ),
        ),
      ),
    );
  }
}

class _MobileBottomNav extends StatelessWidget {
  const _MobileBottomNav({
    required this.items,
    required this.isActive,
    required this.onSelect,
  });

  final List<_NavItemSpec> items;
  final bool Function(BoxHomeView view) isActive;
  final void Function(BoxHomeView view) onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: BoxHomeTokens.surface,
        border: Border(top: BorderSide(color: BoxHomeTokens.slate200)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Row(
        children: [
          for (final item in items)
            Expanded(
              child: Builder(
                builder: (_) {
                  final active = isActive(item.view);
                  return InkWell(
                    onTap: () => onSelect(item.view),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: active
                            ? BoxHomeTokens.amber50
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                item.icon,
                                size: 19,
                                color: active
                                    ? BoxHomeTokens.amber700
                                    : BoxHomeTokens.slate500,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                item.mobileLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: active
                                      ? BoxHomeTokens.amber700
                                      : BoxHomeTokens.slate500,
                                ),
                              ),
                            ],
                          ),
                          if (item.badge != null &&
                              item.view == BoxHomeView.trash)
                            Positioned(
                              top: -2,
                              right: -6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: BoxHomeTokens.amber600,
                                  borderRadius: BorderRadius.circular(
                                    BoxHomeTokens.radiusPill,
                                  ),
                                ),
                                child: Text(
                                  '${item.badge}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// En móvil, deslizar hacia abajo desde el inicio de la vista recarga el
/// inventario como en un navegador: hace lo mismo que `F5` y el botón ↻
/// (`reloadCurrentView`, que conserva el `scrollOffset`).
class _PullToReload extends StatelessWidget {
  const _PullToReload({
    required this.enabled,
    required this.controller,
    required this.child,
  });

  final bool enabled;
  final BoxHomeController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return RefreshIndicator(
      color: BoxHomeTokens.amber600,
      backgroundColor: BoxHomeTokens.surface,
      notificationPredicate: (notification) =>
          notification.depth == 0 &&
          controller.isOnline &&
          !controller.isVersionBlocked &&
          !controller.isSyncing,
      onRefresh: controller.reloadCurrentView,
      child: child,
    );
  }
}

/// Aviso no bloqueante de una versión nueva en GitHub Releases.
class _UpdateAvailableBanner extends StatelessWidget {
  const _UpdateAvailableBanner({
    required this.controller,
    required this.isMobile,
  });

  final BoxHomeController controller;
  final bool isMobile;

  @override
  Widget build(BuildContext context) {
    final version = controller.availableUpdate?.version.toString() ?? '';
    return Container(
      key: const ValueKey('update-available-banner'),
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: isMobile ? 12 : 22,
        vertical: 8,
      ),
      decoration: BoxDecoration(
        color: BoxHomeTokens.sky50,
        border: Border(bottom: BorderSide(color: BoxHomeTokens.sky200)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.system_update_alt_rounded,
            size: 16,
            color: BoxHomeTokens.sky700,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              'Hay una versión nueva de BoxHome: $version',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: BoxHomeTokens.sky700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          BoxHomeButton(
            label: isMobile ? 'Descargar' : 'Descargar ↗',
            small: true,
            variant: BoxHomeButtonVariant.primary,
            onPressed: controller.openUpdateDownload,
          ),
          IconButton(
            onPressed: controller.dismissUpdateBanner,
            tooltip: 'Ocultar hasta la próxima versión',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.close_rounded,
              size: 18,
              color: BoxHomeTokens.sky700,
            ),
          ),
        ],
      ),
    );
  }
}
