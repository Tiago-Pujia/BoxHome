import 'package:material_ui/material_ui.dart';

import 'boxhome_tokens.dart';

/// Construcción del `ThemeData` oficial de BoxHome replicando fielmente
/// los estilos, tipografía, bordes y botones de `prototipo/`.
abstract final class BoxHomeTheme {
  static ThemeData light() {
    const colorScheme = ColorScheme.light(
      primary: BoxHomeTokens.amber600,
      onPrimary: Colors.white,
      secondary: BoxHomeTokens.slate900,
      onSecondary: Colors.white,
      surface: BoxHomeTokens.surface,
      onSurface: BoxHomeTokens.slate900,
      error: BoxHomeTokens.red600,
      onError: Colors.white,
      outline: BoxHomeTokens.slate300,
      outlineVariant: BoxHomeTokens.slate200,
    );

    const baseText = TextStyle(
      fontFamily: BoxHomeTokens.fontSans,
      color: BoxHomeTokens.slate900,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: BoxHomeTokens.fontSans,
      scaffoldBackgroundColor: BoxHomeTokens.slate50,
      canvasColor: BoxHomeTokens.slate50,
      colorScheme: colorScheme,
      dividerColor: BoxHomeTokens.slate200,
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
          color: BoxHomeTokens.slate600,
        ),
        labelLarge: baseText.copyWith(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        bodySmall: baseText.copyWith(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          height: 1.4,
          color: BoxHomeTokens.slate500,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: BoxHomeTokens.surface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 11,
          vertical: 10,
        ),
        hintStyle: baseText.copyWith(
          fontSize: 14,
          color: BoxHomeTokens.slate400,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(BoxHomeTokens.radiusBtn),
          borderSide: const BorderSide(
            color: BoxHomeTokens.slate300,
            width: 1.5,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(BoxHomeTokens.radiusBtn),
          borderSide: const BorderSide(
            color: BoxHomeTokens.slate300,
            width: 1.5,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(BoxHomeTokens.radiusBtn),
          borderSide: const BorderSide(
            color: BoxHomeTokens.amber600,
            width: 1.5,
          ),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(BoxHomeTokens.radiusBtn),
          borderSide: const BorderSide(
            color: BoxHomeTokens.slate200,
            width: 1.5,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: BoxHomeTokens.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(BoxHomeTokens.radiusXl),
        ),
      ),
    );
  }
}
