import 'package:flutter/material.dart';

class SQColors {
  static const navy = Color(0xFF0B1220);
  static const charcoal = Color(0xFF141A26);
  static const surface = Color(0xFF1B2333);
  static const surfaceHigh = Color(0xFF242E42);
  static const amber = Color(0xFFFFB547);
  static const coral = Color(0xFFFF7A59);
  static const teal = Color(0xFF4FD1C5);
  static const violet = Color(0xFF9F7AEA);
  static const pink = Color(0xFFF687B3);
  static const cream = Color(0xFFFFFBF5);
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: SQColors.amber, brightness: brightness).copyWith(
    primary: SQColors.amber,
    onPrimary: const Color(0xFF2A1A00),
    secondary: SQColors.teal,
    tertiary: SQColors.coral,
    surface: dark ? SQColors.charcoal : const Color(0xFFF7F1E6),
    surfaceContainerHighest: dark ? SQColors.surfaceHigh : const Color(0xFFEDE4D3),
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: brightness);
  return base.copyWith(
    scaffoldBackgroundColor: dark ? SQColors.navy : SQColors.cream,
    cardTheme: CardThemeData(
      color: dark ? SQColors.surface : Colors.white,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: scheme.onSurface),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14)),
    ),
    chipTheme: base.chipTheme.copyWith(shape: const StadiumBorder()),
    textTheme: base.textTheme.copyWith(
      headlineSmall: base.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
      titleLarge: base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
      titleMedium: base.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    ),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
  );
}

class CategoryStyle {
  const CategoryStyle(this.color, this.icon);
  final Color color;
  final IconData icon;
}

CategoryStyle categoryStyle(String category) {
  switch (category) {
    case 'conversation':
      return const CategoryStyle(SQColors.coral, Icons.forum_rounded);
    case 'observation':
      return const CategoryStyle(SQColors.teal, Icons.visibility_rounded);
    case 'kindness':
      return const CategoryStyle(SQColors.pink, Icons.favorite_rounded);
    case 'curiosity':
      return const CategoryStyle(SQColors.amber, Icons.lightbulb_rounded);
    case 'courage':
      return const CategoryStyle(SQColors.violet, Icons.shield_rounded);
    default:
      return const CategoryStyle(SQColors.teal, Icons.explore_rounded);
  }
}
