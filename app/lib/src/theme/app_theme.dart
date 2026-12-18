import 'package:flutter/material.dart';

abstract final class AppColors {
  static const surfaceLow = Color(0xFFF5F8FC);
  static const successAccent = Color(0xFF15803D);
  static const warningAccent = Color(0xFFB45309);
  static const success = Color(0xFF14532D);
  static const successLight = Color(0xFFDCFCE7);
  static const warning = Color(0xFF78350F);
  static const warningLight = Color(0xFFFEF3C7);
  static const high = Color(0xFF8E0000);
  static const highLight = Color(0xFFFFEBEE);
  static const primary = Color(0xFF1D6FD0);
  static const secondary = Color(0xFF1E3761);
  static const primaryContainer = Color(0xFFE5F2FC);
  static const secondaryContainer = Color(0xFFDCE9FF);
  static const tertiary = Color(0xFF0284C7);
  static const background = Color(0xFFF5F8FC);
  static const surfaceCard = Color(0xFFFFFFFF);
  static const surfaceContainer = Color(0xFFE9EEF3);
  static const textPrimary = Color(0xFF13233F);
  static const textSecondary = Color(0xFF56657A);
  static const outline = Color(0xFFCBD5E1);
  static const error = Color(0xFFC62828);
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
      scaffoldBackgroundColor: AppColors.surfaceCard,
      fontFamily: 'Poppins',
      textTheme: const TextTheme(
        displaySmall: TextStyle(
          fontSize: 28,
          height: 36 / 28,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.25,
        ),
        headlineMedium: TextStyle(
          color: AppColors.secondary,
          fontSize: 24,
          height: 32 / 24,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.25,
        ),
        headlineSmall: TextStyle(
          color: AppColors.secondary,
          fontSize: 20,
          height: 28 / 20,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
        ),
        titleLarge: TextStyle(
          color: AppColors.secondary,
          fontSize: 18,
          height: 26 / 18,
          fontWeight: FontWeight.w600,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          letterSpacing: 0,
          height: 22 / 16,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: TextStyle(fontSize: 16, height: 24 / 16, letterSpacing: 0),
        bodyMedium: TextStyle(
          fontSize: 14,
          height: 20 / 14,
          letterSpacing: 0.1,
          fontWeight: FontWeight.w600,
          color: AppColors.textSecondary,
        ),
        labelMedium: TextStyle(
          fontSize: 12,
          height: 16 / 12,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.1,
          color: AppColors.textSecondary,
        ),
        labelSmall: TextStyle(
          fontSize: 12,
          height: 16 / 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
        labelLarge: TextStyle(
          fontSize: 14,
          height: 20 / 14,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.1,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        modalBarrierColor: Color(0x661E3761),
        dragHandleColor: AppColors.outline,
        dragHandleSize: Size(40, 6),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: AppColors.primary,
        textColor: AppColors.secondary,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surfaceCard,
        foregroundColor: AppColors.secondary,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 56),
          textStyle: const TextStyle(
            fontFamily: 'Poppins',
            fontWeight: FontWeight.w600,
            fontSize: 16,
            height: 22 / 16,
          ),
          disabledBackgroundColor: AppColors.surfaceContainer,
          disabledForegroundColor: AppColors.textSecondary,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: shape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 52),
          foregroundColor: AppColors.secondary,
          side: const BorderSide(color: AppColors.outline),
          shape: shape,
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.surfaceContainer,
        thickness: 1,
      ),
      chipTheme: const ChipThemeData(
        backgroundColor: AppColors.surfaceLow,
        selectedColor: AppColors.primaryContainer,
        shape: StadiumBorder(),
        side: BorderSide.none,
        padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(minimumSize: const Size.square(48)),
      ),
      expansionTileTheme: const ExpansionTileThemeData(
        shape: Border(),
        collapsedShape: Border(),
        iconColor: AppColors.primary,
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          textStyle: const TextStyle(
            fontFamily: 'Poppins',
            fontSize: 14,
            height: 20 / 14,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
          ),
        ),
      ),
      cardTheme: const CardThemeData(
        color: AppColors.surfaceCard,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20)),
          side: BorderSide(color: AppColors.surfaceContainer),
        ),
        elevation: 0,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceCard,
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        prefixIconColor: AppColors.primary,
        hintStyle: TextStyle(
          color: AppColors.textSecondary,
          fontSize: 16,
          fontWeight: FontWeight.w400,
        ),
        enabledBorder: OutlineInputBorder(
          borderSide: BorderSide(color: AppColors.outline),
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: BorderSide(color: AppColors.primary, width: 2),
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
        errorMaxLines: 3,
      ),
    );
  }
}
