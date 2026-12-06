import 'package:flutter/material.dart';

abstract final class AppColors {
  static const indigo = Color(0xFF393579);
  static const indigoLight = Color(0xFF675FC0);
  static const ivory = Color(0xFFF7F5EF);
  static const gold = Color(0xFFC6A45A);
  static const income = Color(0xFF21865A);
  static const expense = Color(0xFFC34B52);
  static const transfer = Color(0xFF3978B8);
  static const warning = Color(0xFFB77A21);
}

abstract final class AppTheme {
  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.indigo,
      brightness: brightness,
      primary: AppColors.indigo,
      secondary: AppColors.gold,
      surface: brightness == Brightness.light
          ? AppColors.ivory
          : const Color(0xFF171720),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        centerTitle: false,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: brightness == Brightness.light
            ? Colors.white
            : const Color(0xFF242431),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        margin: EdgeInsets.zero,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: scheme.primary.withValues(alpha: 0.12),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
