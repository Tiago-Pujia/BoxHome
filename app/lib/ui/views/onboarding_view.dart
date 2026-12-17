import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/boxhome_tokens.dart';
import '../../state/boxhome_controller.dart';
import '../widgets/boxhome_primitives.dart';

/// Una pantalla de la introducción: ícono grande, título y explicación.
class _OnboardingPage {
  const _OnboardingPage({
    required this.title,
    required this.body,
    this.icons = const [],
    this.showLogo = false,
  });

  final String title;
  final String body;
  final List<IconData> icons;
  final bool showLogo;
}

const _kPages = <_OnboardingPage>[
  _OnboardingPage(
    title: 'Tu casa, ordenada',
    body:
        'BoxHome te ayuda a saber qué guardaste y dónde. Nunca más abrir '
        'cinco cajas para encontrar el alargue.',
    showLogo: true,
  ),
  _OnboardingPage(
    title: 'Lugares, cajas y cosas',
    body:
        'Armás tus lugares (el placard, el altillo, el garaje), adentro de '
        'cada uno van tus cajas, y en cada caja anotás las cosas que tiene, '
        'con fotos y cantidades.',
    icons: [
      Icons.home_outlined,
      Icons.inventory_2_outlined,
      Icons.category_outlined,
    ],
  ),
  _OnboardingPage(
    title: 'Buscá o escaneá',
    body:
        'Escribí lo que buscás y BoxHome te dice en qué caja está. O imprimí '
        'una etiqueta con QR para cada caja: la escaneás con el celular y ves '
        'su contenido sin abrirla.',
    icons: [Icons.search_rounded, Icons.qr_code_2_rounded],
  ),
  _OnboardingPage(
    title: 'Tus datos, en tu Google Drive',
    body:
        'No hace falta crear ninguna cuenta nueva: todo se guarda en una '
        'carpeta de tu propio Google Drive. BoxHome solo puede ver los '
        'archivos que crea ella misma; el resto de tu Drive queda fuera de su '
        'alcance. Sin servidores de terceros.',
    icons: [Icons.cloud_outlined, Icons.lock_outline_rounded],
  ),
  _OnboardingPage(
    title: 'Todos en la misma página',
    body:
        'Invitá a los de tu casa por correo para que puedan editar, o '
        'mostrales el QR para que miren sin necesidad de cuenta. Los cambios '
        'de cualquiera se ven en todos los dispositivos.',
    icons: [Icons.groups_outlined],
  ),
  _OnboardingPage(
    title: '¿Arrancamos?',
    body:
        'Iniciá sesión con Google para crear tu inventario, o escaneá el QR '
        'que te pasaron si te invitaron.',
    icons: [Icons.rocket_launch_outlined],
  ),
];

/// Introducción de 6 pantallas para quien abre BoxHome por primera vez.
/// Se puede omitir en cualquier momento y volver a ver desde Ajustes.
class OnboardingOverlay extends StatefulWidget {
  const OnboardingOverlay({super.key, required this.controller});

  final BoxHomeController controller;

  @override
  State<OnboardingOverlay> createState() => _OnboardingOverlayState();
}

class _OnboardingOverlayState extends State<OnboardingOverlay> {
  final PageController _pageController = PageController();
  int _index = 0;

  BoxHomeController get controller => widget.controller;
  bool get _isLast => _index == _kPages.length - 1;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goTo(int index) {
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _signIn() async {
    await controller.completeOnboarding();
    controller.navigate(BoxHomeView.settings);
    await controller.signInWithGoogleDrive();
  }

  Future<void> _scanInvite() async {
    await controller.completeOnboarding();
    controller.navigate(BoxHomeView.qrScanner);
  }

  @override
  Widget build(BuildContext context) {
    final isMobile =
        MediaQuery.sizeOf(context).width <= BoxHomeTokens.mobileBreakpoint;
    return Positioned.fill(
      child: Material(
        color: BoxHomeTokens.slate50,
        child: SafeArea(
          child: Center(
            // En pantallas grandes el bloque no ocupa todo el alto: tarjeta,
            // puntos y botones quedan juntos y centrados. En el celular usa
            // toda la pantalla (Omitir arriba, botones abajo).
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 520,
                maxHeight: isMobile ? double.infinity : 620,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: _isLast
                          ? const SizedBox(height: 36)
                          : BoxHomeButton(
                              label: 'Omitir',
                              small: true,
                              onPressed: controller.completeOnboarding,
                            ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: PageView.builder(
                        controller: _pageController,
                        itemCount: _kPages.length,
                        onPageChanged: (i) => setState(() => _index = i),
                        itemBuilder: (context, i) =>
                            _OnboardingPageView(page: _kPages[i]),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _PageDots(count: _kPages.length, index: _index),
                    const SizedBox(height: 18),
                    if (_isLast) ...[
                      BoxHomeButton(
                        label: 'Iniciar sesión con Google',
                        variant: BoxHomeButtonVariant.primary,
                        expandWidth: true,
                        onPressed: _signIn,
                      ),
                      const SizedBox(height: 8),
                      BoxHomeButton(
                        label: 'Me invitaron (escanear QR)',
                        variant: BoxHomeButtonVariant.dark,
                        leadingIcon: Icons.qr_code_scanner_rounded,
                        expandWidth: true,
                        onPressed: _scanInvite,
                      ),
                      const SizedBox(height: 8),
                      BoxHomeButton(
                        label: 'Explorar primero',
                        expandWidth: true,
                        onPressed: controller.completeOnboarding,
                      ),
                    ] else
                      Row(
                        children: [
                          Expanded(
                            child: BoxHomeButton(
                              label: 'Atrás',
                              expandWidth: true,
                              onPressed: _index == 0
                                  ? null
                                  : () => _goTo(_index - 1),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: BoxHomeButton(
                              label: 'Siguiente',
                              variant: BoxHomeButtonVariant.primary,
                              expandWidth: true,
                              onPressed: () => _goTo(_index + 1),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OnboardingPageView extends StatelessWidget {
  const _OnboardingPageView({required this.page});

  final _OnboardingPage page;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: BoxHomeCard(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 28),
          child: Column(
            children: [
              if (page.showLogo)
                SvgPicture.asset('assets/branding/isotipo.svg', width: 96)
              else
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final icon in page.icons)
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: BoxHomeTokens.amber50,
                          borderRadius: BorderRadius.circular(
                            BoxHomeTokens.radiusLg,
                          ),
                          border: Border.all(color: BoxHomeTokens.amber100),
                        ),
                        child: Icon(
                          icon,
                          size: 36,
                          color: BoxHomeTokens.amber700,
                        ),
                      ),
                  ],
                ),
              const SizedBox(height: 24),
              Text(
                page.title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: BoxHomeTokens.slate900,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                page.body,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.5,
                  color: BoxHomeTokens.slate600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PageDots extends StatelessWidget {
  const _PageDots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 4),
            width: i == index ? 22 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: i == index
                  ? BoxHomeTokens.amber600
                  : BoxHomeTokens.slate300,
              borderRadius: BorderRadius.circular(BoxHomeTokens.radiusPill),
            ),
          ),
      ],
    );
  }
}
