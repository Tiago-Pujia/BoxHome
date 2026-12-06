import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Tokens oficiales del sistema de diseño de BoxHome,
/// sincronizados 1:1 con `branding/tokens.json` y `prototipo/css/styles.css`.
abstract final class BoxHomeTokens {
  // Escala Slate estructural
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

  // Escala Kraft Ámbar de marca
  static const Color amber700 = Color(0xFFB45309);
  static const Color amber600 = Color(0xFFD97706);
  static const Color amber500 = Color(0xFFF59E0B);
  static const Color amber400 = Color(0xFFFBBF24);
  static const Color amber300 = Color(0xFFFCD34D);
  static const Color amber100 = Color(0xFFFEF3C7);
  static const Color amber50 = Color(0xFFFFFBEB);

  // Semánticos — Conectado / Lock Libre
  static const Color emerald700 = Color(0xFF065F46);
  static const Color emerald600 = Color(0xFF059669);
  static const Color emerald500 = Color(0xFF10B981);
  static const Color emerald200 = Color(0xFFA7F3D0);
  static const Color emerald100 = Color(0xFFD1FAE5);
  static const Color emerald50 = Color(0xFFECFDF5);

  // Semánticos — Sincronizando / Lock Ocupado
  static const Color orange600 = Color(0xFFEA580C);
  static const Color orange500 = Color(0xFFF97316);
  static const Color orange200 = Color(0xFFFED7AA);
  static const Color orange50 = Color(0xFFFFF7ED);

  // Semánticos — Sin Red / Peligro / Purga
  static const Color red700 = Color(0xFF991B1B);
  static const Color red600 = Color(0xFFDC2626);
  static const Color red500 = Color(0xFFEF4444);
  static const Color red300 = Color(0xFFFCA5A5);
  static const Color red200 = Color(0xFFFECACA);
  static const Color red100 = Color(0xFFFEE2E2);
  static const Color red50 = Color(0xFFFEF2F2);

  // Semánticos — Información / Catálogo
  static const Color sky700 = Color(0xFF0369A1);
  static const Color sky600 = Color(0xFF0284C7);
  static const Color sky200 = Color(0xFFBAE6FD);
  static const Color sky50 = Color(0xFFF0F9FF);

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
  static const List<BoxShadow> cardShadow = [
    BoxShadow(
      color: Color(0x140F172A),
      blurRadius: 3,
      offset: Offset(0, 1),
    ),
    BoxShadow(
      color: Color(0x0A0F172A),
      blurRadius: 2,
      offset: Offset(0, 1),
    ),
  ];

  static const List<BoxShadow> heroShadow = [
    BoxShadow(
      color: Color(0x0F0F172A),
      blurRadius: 8,
      offset: Offset(0, 2),
    ),
  ];

  static const List<BoxShadow> floatShadow = [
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

  /// Carga y valida el archivo `assets/branding/tokens.json` empaquetado.
  static Future<Map<String, dynamic>> loadBundledTokensJson() async {
    final raw = await rootBundle.loadString('assets/branding/tokens.json');
    return jsonDecode(raw) as Map<String, dynamic>;
  }
}
