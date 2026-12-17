import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'core/theme/boxhome_theme.dart';
import 'core/theme/boxhome_tokens.dart';
import 'data/drive/drive_credentials_store.dart';
import 'state/boxhome_controller.dart';
import 'ui/boxhome_shell.dart';
import 'ui/widgets/browser_ux_widgets.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(BoxHomeRoot(cliArguments: args));
}

class BoxHomeRoot extends StatefulWidget {
  const BoxHomeRoot({
    super.key,
    this.controller,
    this.cliArguments = const [],
  });

  final BoxHomeController? controller;
  final List<String> cliArguments;

  @override
  State<BoxHomeRoot> createState() => _BoxHomeRootState();
}

class _BoxHomeRootState extends State<BoxHomeRoot> with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  BoxHomeController? _ownedController;
  Object? _bootError;

  BoxHomeController? get _effectiveController =>
      widget.controller ?? _ownedController;

  BoxHomeController? _listenedController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    BoxHomeTokens.applyBrightness(_resolveBrightness());
    _listenTo(widget.controller);
    if (widget.controller == null) {
      _boot();
    }
  }

  @override
  void didUpdateWidget(covariant BoxHomeRoot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _listenTo(_effectiveController);
      _syncBrightness();
    }
  }

  @override
  void didChangePlatformBrightness() => _syncBrightness();

  void _listenTo(BoxHomeController? ctrl) {
    if (identical(ctrl, _listenedController)) return;
    _listenedController?.removeListener(_syncBrightness);
    _listenedController = ctrl;
    ctrl?.addListener(_syncBrightness);
  }

  /// Brillo efectivo según la preferencia de Ajustes (o el sistema operativo).
  Brightness _resolveBrightness() {
    return switch (_effectiveController?.appearance ??
        BoxHomeAppearance.system) {
      BoxHomeAppearance.light => Brightness.light,
      BoxHomeAppearance.dark => Brightness.dark,
      BoxHomeAppearance.system =>
        WidgetsBinding.instance.platformDispatcher.platformBrightness,
    };
  }

  /// Aplica la paleta activa de [BoxHomeTokens] y reconstruye todo el árbol
  /// conservando el estado (vista, historial, scroll y formularios abiertos).
  void _syncBrightness() {
    if (!mounted) return;
    if (!BoxHomeTokens.applyBrightness(_resolveBrightness())) return;
    void rebuild() {
      if (!mounted) return;
      setState(() {});
      void visit(Element element) {
        element.markNeedsBuild();
        element.visitChildren(visit);
      }

      (context as Element).visitChildren(visit);
    }

    final phase = WidgetsBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.idle ||
        phase == SchedulerPhase.postFrameCallbacks) {
      rebuild();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => rebuild());
    }
  }

  Future<void> _boot() async {
    try {
      final created = await BoxHomeController.bootstrapProduction(
        cliArguments: widget.cliArguments,
      );
      if (!mounted) {
        created.dispose();
        return;
      }
      setState(() {
        _ownedController = created;
        _bootError = null;
      });
      _listenTo(created);
      _syncBrightness();
    } catch (e) {
      if (!mounted) return;
      setState(() => _bootError = e);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _listenTo(null);
    _ownedController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _effectiveController;
    return MaterialApp(
      title: 'BoxHome',
      navigatorKey: _navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: BoxHomeTokens.isDark ? BoxHomeTheme.dark() : BoxHomeTheme.light(),
      // Los tokens cambian en el acto: sin interpolar el ThemeData.
      themeAnimationDuration: Duration.zero,
      builder: (context, child) {
        final content = child ?? const SizedBox.shrink();
        if (ctrl == null) return content;
        return AnimatedBuilder(
          animation: ctrl,
          builder: (_, _) => BrowserZoomViewport(
            scale: ctrl.uiScale,
            child: content,
          ),
        );
      },
      home: ctrl != null
          ? BoxHomeShell(
              controller: ctrl,
              navigatorKey: _navigatorKey,
            )
          : Scaffold(
              backgroundColor: BoxHomeTokens.slate50,
              body: Center(
                child: _bootError != null
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Error al iniciar BoxHome: $_bootError',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : CircularProgressIndicator(
                        color: BoxHomeTokens.amber600,
                      ),
              ),
            ),
    );
  }
}
