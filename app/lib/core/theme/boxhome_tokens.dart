import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Colores de marca **fijos** (paleta clara de `branding/tokens.json`), que no
/// cambian con el modo oscuro. Usarlos solo donde el contraste debe ser
/// constante: vista previa de etiquetas PDF y QR (siempre sobre blanco, ver
/// `docs/roadmap.md`), visor del escáner, consola de sincronización y toasts.
/// Para el resto de la UI usar [BoxHomeTokens].
abstract final class BoxHomeFixedColors {
  static const Color slate900 = Color(0xFF0F172A);
  static const Color slate800 = Color(0xFF1E293B);
  static const Color slate700 = Color(0xFF334155);
  static const Color slate600 = Color(0xFF475569);
  static const Color slate500 = Color(0xFF64748B);
  static const Color slate400 = Color(0xFF94A3B8);
  static const Color slate300 = Color(0xFFCBD5E1);
  static const Color slate200 = Color(0xFFE2E8F0);
  static const Color slate100 = Color(0xFFF1F5F9);
  static const Color slate50 = Color(0xFFF8FAFC);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color amber700 = Color(0xFFB45309);
  static const Color amber600 = Color(0xFFD97706);
  static const Color amber500 = Color(0xFFF59E0B);
  static const Color amber400 = Color(0xFFFBBF24);
  static const Color amber300 = Color(0xFFFCD34D);
  static const Color amber100 = Color(0xFFFEF3C7);
  static const Color amber50 = Color(0xFFFFFBEB);
  static const Color emerald700 = Color(0xFF065F46);
  static const Color emerald600 = Color(0xFF059669);
  static const Color emerald500 = Color(0xFF10B981);
  static const Color emerald200 = Color(0xFFA7F3D0);
  static const Color emerald100 = Color(0xFFD1FAE5);
  static const Color emerald50 = Color(0xFFECFDF5);
  static const Color orange600 = Color(0xFFEA580C);
  static const Color orange500 = Color(0xFFF97316);
  static const Color orange200 = Color(0xFFFED7AA);
  static const Color orange50 = Color(0xFFFFF7ED);
  static const Color red700 = Color(0xFF991B1B);
  static const Color red600 = Color(0xFFDC2626);
  static const Color red500 = Color(0xFFEF4444);
  static const Color red300 = Color(0xFFFCA5A5);
  static const Color red200 = Color(0xFFFECACA);
  static const Color red100 = Color(0xFFFEE2E2);
  static const Color red50 = Color(0xFFFEF2F2);
  static const Color sky700 = Color(0xFF0369A1);
  static const Color sky600 = Color(0xFF0284C7);
  static const Color sky200 = Color(0xFFBAE6FD);
  static const Color sky50 = Color(0xFFF0F9FF);
}

/// Paleta resuelta de BoxHome para un brillo dado (claro u oscuro).
/// Los nombres conservan la escala del prototipo; en oscuro la escala Slate se
/// invierte (superficies `colors.dark` de `branding/tokens.json`) y los acentos
/// Kraft Ámbar y semánticos se ajustan para mantener contraste accesible.
@immutable
class BoxHomePalette {
  const BoxHomePalette._({
    required this.slate900,
    required this.slate800,
    required this.slate700,
    required this.slate600,
    required this.slate500,
    required this.slate400,
    required this.slate300,
    required this.slate200,
    required this.slate100,
    required this.slate50,
    required this.surface,
    required this.amber700,
    required this.amber600,
    required this.amber500,
    required this.amber400,
    required this.amber300,
    required this.amber100,
    required this.amber50,
    required this.emerald700,
    required this.emerald600,
    required this.emerald500,
    required this.emerald200,
    required this.emerald100,
    required this.emerald50,
    required this.orange600,
    required this.orange500,
    required this.orange200,
    required this.orange50,
    required this.red700,
    required this.red600,
    required this.red500,
    required this.red300,
    required this.red200,
    required this.red100,
    required this.red50,
    required this.sky700,
    required this.sky600,
    required this.sky200,
    required this.sky50,
  });

  final Color slate900;
  final Color slate800;
  final Color slate700;
  final Color slate600;
  final Color slate500;
  final Color slate400;
  final Color slate300;
  final Color slate200;
  final Color slate100;
  final Color slate50;
  final Color surface;
  final Color amber700;
  final Color amber600;
  final Color amber500;
  final Color amber400;
  final Color amber300;
  final Color amber100;
  final Color amber50;
  final Color emerald700;
  final Color emerald600;
  final Color emerald500;
  final Color emerald200;
  final Color emerald100;
  final Color emerald50;
  final Color orange600;
  final Color orange500;
  final Color orange200;
  final Color orange50;
  final Color red700;
  final Color red600;
  final Color red500;
  final Color red300;
  final Color red200;
  final Color red100;
  final Color red50;
  final Color sky700;
  final Color sky600;
  final Color sky200;
  final Color sky50;

  /// Paleta clara (por defecto), idéntica a `prototipo/css/styles.css`.
  static const light = BoxHomePalette._(
    slate900: Color(0xFF0F172A),
    slate800: Color(0xFF1E293B),
    slate700: Color(0xFF334155),
    slate600: Color(0xFF475569),
    slate500: Color(0xFF64748B),
    slate400: Color(0xFF94A3B8),
    slate300: Color(0xFFCBD5E1),
    slate200: Color(0xFFE2E8F0),
    slate100: Color(0xFFF1F5F9),
    slate50: Color(0xFFF8FAFC),
    surface: Color(0xFFFFFFFF),
    amber700: Color(0xFFB45309),
    amber600: Color(0xFFD97706),
    amber500: Color(0xFFF59E0B),
    amber400: Color(0xFFFBBF24),
    amber300: Color(0xFFFCD34D),
    amber100: Color(0xFFFEF3C7),
    amber50: Color(0xFFFFFBEB),
    emerald700: Color(0xFF065F46),
    emerald600: Color(0xFF059669),
    emerald500: Color(0xFF10B981),
    emerald200: Color(0xFFA7F3D0),
    emerald100: Color(0xFFD1FAE5),
    emerald50: Color(0xFFECFDF5),
    orange600: Color(0xFFEA580C),
    orange500: Color(0xFFF97316),
    orange200: Color(0xFFFED7AA),
    orange50: Color(0xFFFFF7ED),
    red700: Color(0xFF991B1B),
    red600: Color(0xFFDC2626),
    red500: Color(0xFFEF4444),
    red300: Color(0xFFFCA5A5),
    red200: Color(0xFFFECACA),
    red100: Color(0xFFFEE2E2),
    red50: Color(0xFFFEF2F2),
    sky700: Color(0xFF0369A1),
    sky600: Color(0xFF0284C7),
    sky200: Color(0xFFBAE6FD),
    sky50: Color(0xFFF0F9FF),
  );

  /// Paleta oscura basada en `colors.dark` de `branding/tokens.json`.
  static const dark = BoxHomePalette._(
    slate900: Color(0xFFF8FAFC),
    slate800: Color(0xFFF1F5F9),
    slate700: Color(0xFFE2E8F0),
    slate600: Color(0xFFCBD5E1),
    slate500: Color(0xFF94A3B8),
    slate400: Color(0xFF64748B),
    slate300: Color(0xFF475569),
    slate200: Color(0xFF334155),
    slate100: Color(0xFF1E293B),
    slate50: Color(0xFF0B1120),
    surface: Color(0xFF111827),
    amber700: Color(0xFFFBBF24),
    amber600: Color(0xFFD97706),
    amber500: Color(0xFFF59E0B),
    amber400: Color(0xFFFBBF24),
    amber300: Color(0xFF92400E),
    amber100: Color(0xFF3A2A12),
    amber50: Color(0xFF261C0E),
    emerald700: Color(0xFF6EE7B7),
    emerald600: Color(0xFF10B981),
    emerald500: Color(0xFF10B981),
    emerald200: Color(0xFF065F46),
    emerald100: Color(0xFF064E3B),
    emerald50: Color(0xFF052E25),
    orange600: Color(0xFFFB923C),
    orange500: Color(0xFFF97316),
    orange200: Color(0xFF9A3412),
    orange50: Color(0xFF431407),
    red700: Color(0xFFFCA5A5),
    red600: Color(0xFFEF4444),
    red500: Color(0xFFEF4444),
    red300: Color(0xFFB91C1C),
    red200: Color(0xFF991B1B),
    red100: Color(0xFF7F1D1D),
    red50: Color(0xFF450A0A),
    sky700: Color(0xFF7DD3FC),
    sky600: Color(0xFF38BDF8),
    sky200: Color(0xFF075985),
    sky50: Color(0xFF082F49),
  );
}

/// Tokens oficiales del sistema de diseño de BoxHome,
/// sincronizados 1:1 con `branding/tokens.json` y `prototipo/css/styles.css`.
/// Los colores son dinámicos: dependen de la paleta activa (claro/oscuro).
abstract final class BoxHomeTokens {
  static BoxHomePalette _palette = BoxHomePalette.light;

  /// Paleta activa. La cambia `BoxHomeRoot` según la preferencia de apariencia.
  static BoxHomePalette get palette => _palette;

  /// `true` cuando la UI está renderizando en modo oscuro.
  static bool get isDark => identical(_palette, BoxHomePalette.dark);

  /// Activa la paleta correspondiente a [brightness]. Devuelve `true` si cambió.
  static bool applyBrightness(Brightness brightness) {
    final next = brightness == Brightness.dark
        ? BoxHomePalette.dark
        : BoxHomePalette.light;
    if (identical(next, _palette)) return false;
    _palette = next;
    return true;
  }

  // Colores dinámicos (escala Slate, Kraft Ámbar y semánticos).
  static Color get slate900 => _palette.slate900;
  static Color get slate800 => _palette.slate800;
  static Color get slate700 => _palette.slate700;
  static Color get slate600 => _palette.slate600;
  static Color get slate500 => _palette.slate500;
  static Color get slate400 => _palette.slate400;
  static Color get slate300 => _palette.slate300;
  static Color get slate200 => _palette.slate200;
  static Color get slate100 => _palette.slate100;
  static Color get slate50 => _palette.slate50;
  static Color get surface => _palette.surface;
  static Color get amber700 => _palette.amber700;
  static Color get amber600 => _palette.amber600;
  static Color get amber500 => _palette.amber500;
  static Color get amber400 => _palette.amber400;
  static Color get amber300 => _palette.amber300;
  static Color get amber100 => _palette.amber100;
  static Color get amber50 => _palette.amber50;
  static Color get emerald700 => _palette.emerald700;
  static Color get emerald600 => _palette.emerald600;
  static Color get emerald500 => _palette.emerald500;
  static Color get emerald200 => _palette.emerald200;
  static Color get emerald100 => _palette.emerald100;
  static Color get emerald50 => _palette.emerald50;
  static Color get orange600 => _palette.orange600;
  static Color get orange500 => _palette.orange500;
  static Color get orange200 => _palette.orange200;
  static Color get orange50 => _palette.orange50;
  static Color get red700 => _palette.red700;
  static Color get red600 => _palette.red600;
  static Color get red500 => _palette.red500;
  static Color get red300 => _palette.red300;
  static Color get red200 => _palette.red200;
  static Color get red100 => _palette.red100;
  static Color get red50 => _palette.red50;
  static Color get sky700 => _palette.sky700;
  static Color get sky600 => _palette.sky600;
  static Color get sky200 => _palette.sky200;
  static Color get sky50 => _palette.sky50;

  /// Fondo de botones/chips "oscuros" (`.btn--dark`): Slate 900 en claro y un
  /// Slate intermedio en oscuro para que se distingan del lienzo.
  static Color get inkSurface =>
      isDark ? BoxHomeFixedColors.slate600 : BoxHomeFixedColors.slate900;

  // Tipografías oficiales empaquetadas en assets/fonts/
  static const String fontSans = 'Fira Sans';
  static const String fontMono = 'DejaVu Sans Mono';

  // Radios de borde (px)
  static const double radiusSm = 8.0;
  static const double radiusBtn = 10.0;
  static const double radiusMd = 12.0;
  static const double radiusLg = 16.0;
  static const double radiusXl = 22.0;
  static const double radiusPill = 999.0;

  // Espaciado base (px)
  static const double spaceXs = 4.0;
  static const double spaceSm = 8.0;
  static const double spaceMd = 16.0;
  static const double spaceLg = 24.0;
  static const double spaceXl = 32.0;

  // Layout y breakpoints validados en prototipo/css/styles.css
  static const double mobileBreakpoint = 860.0;
  static const double compactStatsBreakpoint = 640.0;
  static const double sidebarWidth = 264.0;
  static const double mainMaxWidth = 1140.0;

  // Sombras fieles a --shadow-card y --shadow-float
  static List<BoxShadow> get cardShadow =>
      isDark ? _darkCardShadow : _lightCardShadow;

  static const List<BoxShadow> _lightCardShadow = [
    BoxShadow(color: Color(0x140F172A), blurRadius: 3, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1)),
  ];

  static List<BoxShadow> get heroShadow =>
      isDark ? _darkHeroShadow : _lightHeroShadow;

  static const List<BoxShadow> _lightHeroShadow = [
    BoxShadow(color: Color(0x0F0F172A), blurRadius: 8, offset: Offset(0, 2)),
  ];

  static List<BoxShadow> get floatShadow =>
      isDark ? _darkFloatShadow : _lightFloatShadow;

  static const List<BoxShadow> _lightFloatShadow = [
    BoxShadow(
      color: Color(0x290F172A),
      blurRadius: 28,
      spreadRadius: -6,
      offset: Offset(0, 12),
    ),
    BoxShadow(
      color: Color(0x140F172A),
      blurRadius: 10,
      spreadRadius: -4,
      offset: Offset(0, 4),
    ),
  ];

  static const List<BoxShadow> _darkCardShadow = [
    BoxShadow(color: Color(0x66000000), blurRadius: 3, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x33000000), blurRadius: 2, offset: Offset(0, 1)),
  ];

  static const List<BoxShadow> _darkHeroShadow = [
    BoxShadow(color: Color(0x4D000000), blurRadius: 8, offset: Offset(0, 2)),
  ];

  static const List<BoxShadow> _darkFloatShadow = [
    BoxShadow(
      color: Color(0x99000000),
      blurRadius: 28,
      spreadRadius: -6,
      offset: Offset(0, 12),
    ),
    BoxShadow(
      color: Color(0x66000000),
      blurRadius: 10,
      spreadRadius: -4,
      offset: Offset(0, 4),
    ),
  ];

  /// Carga y valida el archivo `assets/branding/tokens.json` empaquetado.
  static Future<Map<String, dynamic>> loadBundledTokensJson() async {
    final raw = await rootBundle.loadString('assets/branding/tokens.json');
    return jsonDecode(raw) as Map<String, dynamic>;
  }
}
