import 'package:flutter/material.dart';

class AppColors {
  static const background = Color(0xFFF4F6FA);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceMuted = Color(0xFFF8FAFC);
  static const border = Color(0xFFE5E8EB);
  static const inkPrimary = Color(0xFF191F28);
  static const inkSecondary = Color(0xFF4E5968);
  static const inkMuted = Color(0xFF8B95A1);

  static const primary = Color(0xFF3182F6);
  static const primaryDark = Color(0xFF1B64DA);
  static const primarySoft = Color(0xFFEFF6FF);

  static const emerald = Color(0xFF10B981);
  static const emeraldDark = Color(0xFF047857);
  static const emeraldSoft = Color(0xFFECFDF5);

  static const amber = Color(0xFFF59E0B);
  static const amberDark = Color(0xFFB45309);
  static const amberSoft = Color(0xFFFFFBEB);

  static const rose = Color(0xFFF43F5E);
  static const roseDark = Color(0xFFBE123C);
  static const roseSoft = Color(0xFFFFF1F2);

  static const indigo = Color(0xFF6366F1);
  static const indigoDark = Color(0xFF4338CA);
  static const indigoSoft = Color(0xFFEEF2FF);

  static const purple = Color(0xFF8B5CF6);
  static const teal = Color(0xFF14B8A6);
  static const sky = Color(0xFF0EA5E9);
  static const slate = Color(0xFF64748B);
}

class AppTheme {
  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        brightness: Brightness.light,
        surface: AppColors.surface,
      ),
      scaffoldBackgroundColor: AppColors.background,
    );

    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.inkPrimary,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.border,
        thickness: 1,
        space: 1,
      ),
      textTheme: base.textTheme.apply(
        bodyColor: AppColors.inkPrimary,
        displayColor: AppColors.inkPrimary,
      ),
    );
  }
}
