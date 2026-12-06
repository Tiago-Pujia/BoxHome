import 'package:material_ui/material_ui.dart';

import 'core/theme/boxhome_theme.dart';
import 'core/theme/boxhome_tokens.dart';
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

class _BoxHomeRootState extends State<BoxHomeRoot> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  BoxHomeController? _ownedController;
  Object? _bootError;

  BoxHomeController? get _effectiveController =>
      widget.controller ?? _ownedController;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _boot();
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
    } catch (e) {
      if (!mounted) return;
      setState(() => _bootError = e);
    }
  }

  @override
  void dispose() {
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
      theme: BoxHomeTheme.light(),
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
                    : const CircularProgressIndicator(
                        color: BoxHomeTokens.amber600,
                      ),
              ),
            ),
    );
  }
}
