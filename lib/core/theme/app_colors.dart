import 'package:flutter/material.dart';

class AppSpacing {
  AppSpacing._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
}

class AppRadii {
  AppRadii._();

  static const double field = 12;
  static const double card = 20;
  static const double pill = 999;
  static const double bubble = 18;
  static const double bubbleTail = 6;
}

class AppColors {
  AppColors._();

  // Cor base da identidade Zapi (mascote e marca)
  static const Color emerald = Color(0xFF00A884);
  static const Color emeraldDark = Color(0xFF00876A);
  static const Color emeraldBright = Color(0xFF00C897);

  // Tema Claro — tokens centralizados
  static const Color lightBackground = Color(0xFFF6F7F5);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceAlt = Color(0xFFECEFEB);
  static const Color lightBorder = Color(0xFFE3E6E2);
  static const Color lightTextPrimary = Color(0xFF14171A);
  static const Color lightTextSecondary = Color(0xFF5F6870);

  // Tema Escuro — tokens centralizados
  static const Color darkBackground = Color(0xFF0E1114);
  static const Color darkSurface = Color(0xFF161A1F);
  static const Color darkSurfaceAlt = Color(0xFF1E2329);
  static const Color darkBorder = Color(0xFF2A3038);
  static const Color darkTextPrimary = Color(0xFFE8EAED);
  static const Color darkTextSecondary = Color(0xFF9AA3AD);

  // Estados semânticos
  static const Color errorLight = Color(0xFFDC2626);
  static const Color errorDark = Color(0xFFF87171);
  static const Color success = Color(0xFF16A34A);
  static const Color warning = Color(0xFFD97706);

  static Color background(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkBackground
          : lightBackground;

  static Color surface(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkSurface
          : lightSurface;

  static Color surface2(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkSurfaceAlt
          : lightSurfaceAlt;

  static Color border(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkBorder
          : lightBorder;

  static Color textPrimary(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkTextPrimary
          : lightTextPrimary;

  static Color textSecondary(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkTextSecondary
          : lightTextSecondary;

  static Color accentOf(BuildContext context) =>
      Theme.of(context).colorScheme.primary;
}

enum AccentPreset {
  esmeralda(
    id: 'esmeralda',
    label: 'Esmeralda',
    primaryLight: Color(0xFF00A884),
    secondaryLight: Color(0xFF00876A),
    primaryDark: Color(0xFF00C897),
    secondaryDark: Color(0xFF00A884),
    onPrimaryDark: Color(0xFF04221B),
  ),
  oceano(
    id: 'oceano',
    label: 'Oceano',
    primaryLight: Color(0xFF0284C7),
    secondaryLight: Color(0xFF0369A1),
    primaryDark: Color(0xFF38BDF8),
    secondaryDark: Color(0xFF0284C7),
    onPrimaryDark: Color(0xFF06202E),
  ),
  violeta(
    id: 'violeta',
    label: 'Violeta',
    primaryLight: Color(0xFF7C3AED),
    secondaryLight: Color(0xFF6D28D9),
    primaryDark: Color(0xFFA78BFA),
    secondaryDark: Color(0xFF7C3AED),
    onPrimaryDark: Color(0xFF1E0B3B),
  ),
  ambar(
    id: 'ambar',
    label: 'Âmbar',
    primaryLight: Color(0xFFD97706),
    secondaryLight: Color(0xFFB45309),
    primaryDark: Color(0xFFFBBF24),
    secondaryDark: Color(0xFFD97706),
    onPrimaryDark: Color(0xFF2B1803),
  ),
  rosa(
    id: 'rosa',
    label: 'Rosa',
    primaryLight: Color(0xFFDB2777),
    secondaryLight: Color(0xFFBE185D),
    primaryDark: Color(0xFFF472B6),
    secondaryDark: Color(0xFFDB2777),
    onPrimaryDark: Color(0xFF330619),
  );

  const AccentPreset({
    required this.id,
    required this.label,
    required this.primaryLight,
    required this.secondaryLight,
    required this.primaryDark,
    required this.secondaryDark,
    required this.onPrimaryDark,
  });

  final String id;
  final String label;
  final Color primaryLight;
  final Color secondaryLight;
  final Color primaryDark;
  final Color secondaryDark;
  final Color onPrimaryDark;

  static AccentPreset fromId(String? id) {
    for (final preset in values) {
      if (preset.id == id) return preset;
    }
    return AccentPreset.esmeralda;
  }
}
