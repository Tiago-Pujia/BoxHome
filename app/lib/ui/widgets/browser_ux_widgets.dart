import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/boxhome_tokens.dart';
import '../../state/boxhome_controller.dart';
import 'boxhome_primitives.dart';

/// Detecta si el foco primario actual pertenece a un campo de texto editable
/// (`EditableText` / `TextField`) para jamás interceptar teclas de edición o
/// desplazamiento (`Home`, `End`, `PageUp`, `PageDown`, `Backspace`, `Space`).
bool isEditableTextFocused() {
  final primary = FocusManager.instance.primaryFocus;
  final ctx = primary?.context;
  if (ctx == null) return false;
  if (ctx.widget is EditableText) return true;
  return ctx.findAncestorWidgetOfExactType<EditableText>() != null;
}

/// Diálogo de confirmación cuando el usuario intenta cerrar un formulario,
/// retroceder o recargar con cambios pendientes sin guardar (`RNF-06`).
Future<bool> showDiscardUnsavedChangesDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(16),
      backgroundColor: BoxHomeTokens.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(BoxHomeTokens.radiusXl),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '¿Descartar cambios sin guardar?',
                style: TextStyle(
                  fontSize: 17.5,
                  fontWeight: FontWeight.w700,
                  color: BoxHomeTokens.slate900,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Tenés modificaciones pendientes en el formulario abierto. Si salís ahora, esos cambios no se guardarán.',
                style: TextStyle(
                  fontSize: 13,
                  color: BoxHomeTokens.slate600,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 18),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  BoxHomeButton(
                    label: 'Seguir editando',
                    onPressed: () => Navigator.of(ctx).pop(false),
                  ),
                  BoxHomeButton(
                    label: 'Descartar cambios',
                    variant: BoxHomeButtonVariant.danger,
                    onPressed: () => Navigator.of(ctx).pop(true),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return result ?? false;
}

/// Viewport adaptable de zoom de interfaz (`80%` – `150%`) estilo navegador web:
/// ajusta el tamaño lógico de `MediaQuery` y escala mediante `FittedBox` para
/// preservar *hit-testing* exacto y *breakpoints* responsivos sin desbordes.
class BrowserZoomViewport extends StatelessWidget {
  const BrowserZoomViewport({
    super.key,
    required this.scale,
    required this.child,
  });

  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if ((scale - 1.0).abs() < 0.005) {
      return child;
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedWidth ||
            !constraints.hasBoundedHeight ||
            constraints.maxWidth <= 0 ||
            constraints.maxHeight <= 0) {
          return child;
        }
        final mq = MediaQuery.of(context);
        final virtualWidth = constraints.maxWidth / scale;
        final virtualHeight = constraints.maxHeight / scale;
        final virtualSize = Size(virtualWidth, virtualHeight);

        return FittedBox(
          fit: BoxFit.fill,
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: virtualWidth,
            height: virtualHeight,
            child: MediaQuery(
              data: mq.copyWith(size: virtualSize),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// Barra compacta de filtrado en página (`Ctrl + F` / `Cmd + F`) para pantallas
/// de detalle de almacén, ficha de caja y papelera.
class BrowserFindBar extends StatefulWidget {
  const BrowserFindBar({
    super.key,
    required this.controller,
    required this.matchCount,
    required this.totalCount,
    this.hintText = 'Filtrar en esta pantalla...',
  });

  final BoxHomeController controller;
  final int matchCount;
  final int totalCount;
  final String hintText;

  @override
  State<BrowserFindBar> createState() => _BrowserFindBarState();
}

class _BrowserFindBarState extends State<BrowserFindBar> {
  late final TextEditingController _textCtrl;
  final FocusNode _focusNode = FocusNode();
  int _lastSignal = -1;

  @override
  void initState() {
    super.initState();
    _textCtrl = TextEditingController(text: widget.controller.inlineFindQuery);
    _lastSignal = widget.controller.focusPageFilterSignal;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void didUpdateWidget(covariant BrowserFindBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_textCtrl.text != widget.controller.inlineFindQuery) {
      _textCtrl.value = TextEditingValue(
        text: widget.controller.inlineFindQuery,
        selection: TextSelection.collapsed(
          offset: widget.controller.inlineFindQuery.length,
        ),
      );
    }
    if (widget.controller.focusPageFilterSignal != _lastSignal) {
      _lastSignal = widget.controller.focusPageFilterSignal;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _focusNode.requestFocus();
          _textCtrl.selection = TextSelection(
            baseOffset: 0,
            extentOffset: _textCtrl.text.length,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasQuery = widget.controller.inlineFindQuery.trim().isNotEmpty;
    final statusLabel = hasQuery
        ? '${widget.matchCount} de ${widget.totalCount}'
        : '${widget.totalCount}';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
      decoration: BoxDecoration(
        color: BoxHomeTokens.surface,
        borderRadius: BorderRadius.circular(BoxHomeTokens.radiusMd),
        border: Border.all(color: BoxHomeTokens.amber500, width: 1.5),
        boxShadow: BoxHomeTokens.cardShadow,
      ),
      child: Row(
        children: [
          const Icon(
            Icons.manage_search_rounded,
            size: 19,
            color: BoxHomeTokens.amber700,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _textCtrl,
              focusNode: _focusNode,
              onChanged: widget.controller.setInlineFindQuery,
              decoration: InputDecoration(
                hintText: widget.hintText,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 6),
              ),
              style: const TextStyle(fontSize: 13.5),
            ),
          ),
          const SizedBox(width: 8),
          BoxHomePill(
            text: statusLabel,
            tone: hasQuery && widget.matchCount == 0
                ? BoxHomePillTone.danger
                : BoxHomePillTone.id,
          ),
          if (hasQuery) ...[
            const SizedBox(width: 6),
            InkWell(
              onTap: () {
                _textCtrl.clear();
                widget.controller.setInlineFindQuery('');
                _focusNode.requestFocus();
              },
              borderRadius: BorderRadius.circular(8),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Text(
                  'Limpiar',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: BoxHomeTokens.slate600,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(width: 4),
          Tooltip(
            message: 'Cerrar filtro en página (Esc)',
            child: InkWell(
              onTap: widget.controller.closeInlineFind,
              borderRadius: BorderRadius.circular(8),
              child: const SizedBox(
                width: 30,
                height: 30,
                child: Icon(
                  Icons.close_rounded,
                  size: 17,
                  color: BoxHomeTokens.slate600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Interceptor global de teclado, botones laterales del ratón (`Mouse 4` /
/// `Mouse 5`), rueda con `Ctrl` y gesto/botón Atrás (`PopScope`) en ventana única.
class BrowserInputInterceptor extends StatefulWidget {
  const BrowserInputInterceptor({
    super.key,
    required this.controller,
    required this.navigatorKey,
    required this.scrollController,
    required this.child,
  });

  final BoxHomeController controller;
  final GlobalKey<NavigatorState> navigatorKey;
  final ScrollController scrollController;
  final Widget child;

  @override
  State<BrowserInputInterceptor> createState() =>
      _BrowserInputInterceptorState();
}

class _BrowserInputInterceptorState extends State<BrowserInputInterceptor> {
  DateTime? _lastMouseNavAt;
  DateTime? _lastWheelZoomAt;
  bool _confirmDialogOpen = false;

  BoxHomeController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    super.dispose();
  }

  bool get _isInteractionBlocked =>
      !controller.isOnline || controller.isVersionBlocked;

  bool get _hasTopDialogRoute =>
      widget.navigatorKey.currentState?.canPop() ?? false;

  Future<bool> _confirmIfDirty() async {
    if (!controller.dirtyRegistry.hasUnsavedChanges) return true;
    if (_confirmDialogOpen) return false;
    final navCtx = widget.navigatorKey.currentContext ?? context;
    _confirmDialogOpen = true;
    try {
      return await showDiscardUnsavedChangesDialog(navCtx);
    } finally {
      _confirmDialogOpen = false;
    }
  }

  Future<void> _guardedHistoryStep({required bool back}) async {
    if (_isInteractionBlocked) return;
    if (_hasTopDialogRoute) {
      if (back) {
        await widget.navigatorKey.currentState?.maybePop();
      }
      return;
    }
    if (back && controller.syncDrawerOpen) {
      controller.toggleSyncDrawer(false);
      return;
    }
    if (!await _confirmIfDirty()) return;
    if (back) {
      controller.goBack();
    } else {
      controller.goForward();
    }
  }

  Future<void> _guardedNavigateHome() async {
    if (_isInteractionBlocked || _hasTopDialogRoute) return;
    if (!await _confirmIfDirty()) return;
    controller.navigateHomeRoot();
  }

  Future<void> _guardedReload({required bool force}) async {
    if (_isInteractionBlocked) return;
    if (!await _confirmIfDirty()) return;
    if (_hasTopDialogRoute) {
      widget.navigatorKey.currentState?.popUntil((route) => route.isFirst);
    }
    await controller.reloadCurrentView(force: force);
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (_isInteractionBlocked) return;
    final isBack = (event.buttons & kBackMouseButton) != 0;
    final isForward = (event.buttons & kForwardMouseButton) != 0;
    if (!isBack && !isForward) return;

    final now = DateTime.now();
    if (_lastMouseNavAt != null &&
        now.difference(_lastMouseNavAt!) < const Duration(milliseconds: 180)) {
      return;
    }
    _lastMouseNavAt = now;
    _guardedHistoryStep(back: isBack);
  }

  void _handlePointerSignal(PointerSignalEvent signal) {
    if (_isInteractionBlocked) return;
    if (signal is! PointerScrollEvent) return;
    final kb = HardwareKeyboard.instance;
    if (!kb.isControlPressed && !kb.isMetaPressed) return;

    final now = DateTime.now();
    if (_lastWheelZoomAt != null &&
        now.difference(_lastWheelZoomAt!) < const Duration(milliseconds: 55)) {
      return;
    }
    _lastWheelZoomAt = now;
    if (signal.scrollDelta.dy < 0) {
      controller.zoomIn();
    } else if (signal.scrollDelta.dy > 0) {
      controller.zoomOut();
    }
  }

  void _scrollToEdge({required bool top}) {
    if (!widget.scrollController.hasClients) return;
    final pos = widget.scrollController.position;
    final target = top ? 0.0 : pos.maxScrollExtent;
    widget.scrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
    );
  }

  void _scrollByPage(int direction) {
    if (!widget.scrollController.hasClients) return;
    final pos = widget.scrollController.position;
    final delta = pos.viewportDimension * 0.85 * direction;
    final target = (pos.pixels + delta).clamp(0.0, pos.maxScrollExtent);
    widget.scrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
    );
  }

  bool _onHardwareKey(KeyEvent event) {
    if (_isInteractionBlocked) return false;
    final isDown = event is KeyDownEvent;
    final isRepeat = event is KeyRepeatEvent;
    if (!isDown && !isRepeat) return false;

    final kb = HardwareKeyboard.instance;
    final ctrlOrMeta = kb.isControlPressed || kb.isMetaPressed;
    final alt = kb.isAltPressed;
    final shift = kb.isShiftPressed;
    final key = event.logicalKey;

    if (isDown && key == LogicalKeyboardKey.escape) {
      if (_hasTopDialogRoute) {
        widget.navigatorKey.currentState?.maybePop();
        return true;
      }
      if (controller.syncDrawerOpen) {
        controller.toggleSyncDrawer(false);
        return true;
      }
      if (controller.inlineFindOpen) {
        controller.closeInlineFind();
        return true;
      }
      if (isEditableTextFocused()) {
        FocusManager.instance.primaryFocus?.unfocus();
        return true;
      }
      return false;
    }

    if (isDown) {
      // Recarga F5 / Ctrl+F5 / Ctrl+R / Ctrl+Shift+R
      if (key == LogicalKeyboardKey.f5) {
        _guardedReload(force: ctrlOrMeta || shift);
        return true;
      }
      if (ctrlOrMeta && !alt && key == LogicalKeyboardKey.keyR) {
        _guardedReload(force: shift);
        return true;
      }

      // Historial Atrás / Adelante / Inicio (Alt+←/→, Cmd+[/], Alt+Home)
      final metaBack =
          kb.isMetaPressed &&
          !alt &&
          (key == LogicalKeyboardKey.bracketLeft ||
              (!isEditableTextFocused() &&
                  key == LogicalKeyboardKey.arrowLeft));
      if ((alt && !ctrlOrMeta && key == LogicalKeyboardKey.arrowLeft) ||
          metaBack) {
        _guardedHistoryStep(back: true);
        return true;
      }

      final metaForward =
          kb.isMetaPressed &&
          !alt &&
          (key == LogicalKeyboardKey.bracketRight ||
              (!isEditableTextFocused() &&
                  key == LogicalKeyboardKey.arrowRight));
      if ((alt && !ctrlOrMeta && key == LogicalKeyboardKey.arrowRight) ||
          metaForward) {
        _guardedHistoryStep(back: false);
        return true;
      }

      if (alt && !ctrlOrMeta && key == LogicalKeyboardKey.home) {
        _guardedNavigateHome();
        return true;
      }

      // Búsqueda rápida Ctrl+K y en página Ctrl+F
      if (ctrlOrMeta && !alt && !shift && key == LogicalKeyboardKey.keyK) {
        if (!_hasTopDialogRoute) {
          controller.triggerGlobalQuickSearch();
          return true;
        }
      }
      if (ctrlOrMeta && !alt && !shift && key == LogicalKeyboardKey.keyF) {
        if (!_hasTopDialogRoute) {
          controller.triggerInPageFind();
          return true;
        }
      }

      // Zoom Ctrl + +/=/NumpadAdd, Ctrl + -/NumpadSubtract, Ctrl + 0
      if (ctrlOrMeta &&
          !alt &&
          (key == LogicalKeyboardKey.equal ||
              key == LogicalKeyboardKey.add ||
              key == LogicalKeyboardKey.numpadAdd)) {
        controller.zoomIn();
        return true;
      }
      if (ctrlOrMeta &&
          !alt &&
          (key == LogicalKeyboardKey.minus ||
              key == LogicalKeyboardKey.numpadSubtract)) {
        controller.zoomOut();
        return true;
      }
      if (ctrlOrMeta &&
          !alt &&
          (key == LogicalKeyboardKey.digit0 ||
              key == LogicalKeyboardKey.numpad0)) {
        controller.resetZoom();
        return true;
      }
    }

    // Desplazamiento sin modificadores cuando NO hay un EditableText enfocado
    if (!ctrlOrMeta &&
        !alt &&
        !shift &&
        !_hasTopDialogRoute &&
        !isEditableTextFocused()) {
      if (isDown && key == LogicalKeyboardKey.home) {
        _scrollToEdge(top: true);
        return true;
      }
      if (isDown && key == LogicalKeyboardKey.end) {
        _scrollToEdge(top: false);
        return true;
      }
      if (key == LogicalKeyboardKey.pageUp) {
        _scrollByPage(-1);
        return true;
      }
      if (key == LogicalKeyboardKey.pageDown) {
        _scrollByPage(1);
        return true;
      }
    }

    return false;
  }

  Future<void> _handleAndroidSystemPop() async {
    if (_isInteractionBlocked) return;
    if (controller.syncDrawerOpen) {
      controller.toggleSyncDrawer(false);
      return;
    }
    if (controller.inlineFindOpen) {
      controller.closeInlineFind();
      return;
    }
    if (!await _confirmIfDirty()) return;
    if (controller.canGoBack) {
      controller.goBack();
    }
  }

  @override
  Widget build(BuildContext context) {
    final allowOsExit =
        !controller.syncDrawerOpen &&
        !controller.inlineFindOpen &&
        !controller.dirtyRegistry.hasUnsavedChanges &&
        !controller.canGoBack;

    return PopScope<Object?>(
      canPop: allowOsExit,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleAndroidSystemPop();
      },
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _handlePointerDown,
        onPointerSignal: _handlePointerSignal,
        child: widget.child,
      ),
    );
  }
}
