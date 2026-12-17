import 'package:material_ui/material_ui.dart';

import 'boxhome_tokens.dart';

/// Construcción del `ThemeData` oficial de BoxHome replicando fielmente
/// los estilos, tipografía, bordes y botones de `prototipo/`.
abstract final class BoxHomeTheme {
  static ThemeData light() => _build(BoxHomePalette.light, Brightness.light);

  /// Tema oscuro basado en `colors.dark` de `branding/tokens.json`.
  static ThemeData dark() => _build(BoxHomePalette.dark, Brightness.dark);

  static ThemeData _build(BoxHomePalette p, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final base = isDark ? const ColorScheme.dark() : const ColorScheme.light();
    final colorScheme = base.copyWith(
      primary: p.amber600,
      onPrimary: Colors.white,
      secondary: p.slate900,
      onSecondary: isDark ? BoxHomeFixedColors.slate900 : Colors.white,
      surface: p.surface,
      onSurface: p.slate900,
      error: p.red600,
      onError: Colors.white,
      outline: p.slate300,
      outlineVariant: p.slate200,
    );

    final baseText = TextStyle(
      fontFamily: BoxHomeTokens.fontSans,
      color: p.slate900,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: BoxHomeTokens.fontSans,
      scaffoldBackgroundColor: p.slate50,
      canvasColor: p.slate50,
      colorScheme: colorScheme,
      dividerColor: p.slate200,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      textTheme: TextTheme(
        displaySmall: baseText.copyWith(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          height: 1.2,
        ),
        headlineSmall: baseText.copyWith(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          height: 1.25,
        ),
        titleLarge: baseText.copyWith(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          height: 1.2,
        ),
        titleMedium: baseText.copyWith(
          fontSize: 16.5,
          fontWeight: FontWeight.w700,
          height: 1.3,
        ),
        bodyLarge: baseText.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w400,
          height: 1.5,
        ),
        bodyMedium: baseText.copyWith(
          fontSize: 13.5,
          fontWeight: FontWeight.w400,
          height: 1.45,
          color: p.slate600,
        ),
        labelLarge: baseText.copyWith(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        bodySmall: baseText.copyWith(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          height: 1.4,
          color: p.slate500,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 11,
          vertical: 10,
        ),
        hintStyle: baseText.copyWith(
          fontSize: 14,
          color: p.slate400,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(BoxHomeTokens.radiusBtn),
          borderSide: BorderSide(
            color: p.slate300,
            width: 1.5,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(BoxHomeTokens.radiusBtn),
          borderSide: BorderSide(
            color: p.slate300,
            width: 1.5,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(BoxHomeTokens.radiusBtn),
          borderSide: BorderSide(
            color: p.amber600,
            width: 1.5,
          ),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(BoxHomeTokens.radiusBtn),
          borderSide: BorderSide(
            color: p.slate200,
            width: 1.5,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(BoxHomeTokens.radiusXl),
        ),
      ),
    );
  }
}
