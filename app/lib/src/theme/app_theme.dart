import 'package:flutter/material.dart';

abstract final class AppColors {
  static const success = Color(0xFF14532D);
  static const successLight = Color(0xFFDCFCE7);
  static const warning = Color(0xFF78350F);
  static const warningLight = Color(0xFFFEF3C7);
  static const high = Color(0xFF93000A);
  static const highLight = Color(0xFFFFDAD6);
  static const primary = Color(0xFF1D6FD0);
  static const secondary = Color(0xFF1E3761);
  static const primaryContainer = Color(0xFFD6E3FF);
  static const secondaryContainer = Color(0xFFE8F0FE);
  static const tertiary = Color(0xFF006492);
  static const background = Color(0xFFF5F8FC);
  static const surfaceCard = Color(0xFFFFFFFF);
  static const surfaceContainer = Color(0xFFE9EEF3);
  static const textPrimary = Color(0xFF13233F);
  static const textSecondary = Color(0xFF4B5A70);
  static const outline = Color(0xFF6B7A90);
  static const error = Color(0xFFBA1A1A);
}

abstract final class AppTheme {
  static ThemeData get light {
    const shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(16)),
    );
    const colors = ColorScheme.light(
      primary: AppColors.primary,
      secondary: AppColors.secondary,
      tertiary: AppColors.tertiary,
      secondaryContainer: AppColors.secondaryContainer,
      primaryContainer: AppColors.primaryContainer,
      onSurface: AppColors.textPrimary,
      onSurfaceVariant: AppColors.textSecondary,
      surface: AppColors.surfaceCard,
      outline: AppColors.outline,
      error: AppColors.error,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      scaffoldBackgroundColor: AppColors.background,
      fontFamily: 'Poppins',
      textTheme: const TextTheme(
        displaySmall: TextStyle(
          fontSize: 28,
          height: 34 / 28,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.25,
        ),
        headlineMedium: TextStyle(
          fontSize: 24,
          height: 32 / 24,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.25,
        ),
        headlineSmall: TextStyle(
          fontSize: 20,
          height: 28 / 20,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.1,
        ),
        titleLarge: TextStyle(
          fontSize: 18,
          height: 26 / 18,
          fontWeight: FontWeight.w600,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          height: 24 / 16,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: TextStyle(fontSize: 15, height: 23 / 15),
        bodyMedium: TextStyle(fontSize: 14, height: 21 / 14),
        labelLarge: TextStyle(
          fontSize: 14,
          height: 20 / 14,
          fontWeight: FontWeight.w500,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.secondary,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 52),
          shape: shape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 52),
          shape: shape,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
      cardTheme: const CardThemeData(
        color: AppColors.surfaceCard,
        margin: EdgeInsets.zero,
        shape: shape,
        elevation: 0,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceCard,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
        ),
        errorMaxLines: 3,
      ),
    );
  }
}
