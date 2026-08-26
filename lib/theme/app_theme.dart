import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTheme {
  // YouTube Color Palette
  static const Color ytBackground = Color(0xFF0F0F0F);
  static const Color ytSurface = Color(0xFF212121);
  static const Color ytSurfaceElevated = Color(0xFF282828);
  static const Color ytBorder = Color(0xFF383838);
  static const Color ytRed = Color(0xFFFF0000);
  static const Color ytRedDark = Color(0xFFCC0000);
  
  static const Color ytTextPrimary = Color(0xFFF1F1F1);
  static const Color ytTextSecondary = Color(0xFFAAAAAA);
  static const Color ytTextTertiary = Color(0xFF717171);

  static const Color ytChipBackground = Color(0xFF272727);
  static const Color ytChipSelected = Color(0xFFF1F1F1);
  static const Color ytChipSelectedText = Color(0xFF0F0F0F);

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: ytBackground,
      primaryColor: ytRed,
      colorScheme: const ColorScheme.dark(
        primary: ytRed,
        secondary: ytRed,
        surface: ytSurface,
        surfaceContainer: ytSurface,
        surfaceContainerHigh: ytSurfaceElevated,
        onPrimary: Colors.white,
        onSurface: ytTextPrimary,
        outline: ytBorder,
      ),
      textTheme: GoogleFonts.robotoTextTheme(
        ThemeData.dark().textTheme,
      ).copyWith(
        titleLarge: const TextStyle(
          color: ytTextPrimary,
          fontSize: 18,
          fontWeight: FontWeight.bold,
          letterSpacing: -0.2,
        ),
        titleMedium: const TextStyle(
          color: ytTextPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.1,
        ),
        bodyLarge: const TextStyle(
          color: ytTextPrimary,
          fontSize: 14,
        ),
        bodyMedium: const TextStyle(
          color: ytTextSecondary,
          fontSize: 13,
        ),
        bodySmall: const TextStyle(
          color: ytTextTertiary,
          fontSize: 11,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: ytBackground,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: ytTextPrimary),
        titleTextStyle: TextStyle(
          color: ytTextPrimary,
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: ytBackground,
        selectedItemColor: ytTextPrimary,
        unselectedItemColor: ytTextSecondary,
        type: BottomNavigationBarType.fixed,
        elevation: 8,
        selectedLabelStyle: TextStyle(fontSize: 10, fontWeight: FontWeight.w500),
        unselectedLabelStyle: TextStyle(fontSize: 10),
      ),
      dividerTheme: const DividerThemeData(
        color: ytBorder,
        thickness: 0.5,
        space: 1,
      ),
      cardTheme: CardThemeData(
        color: ytSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: ytSurfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: ytSurfaceElevated,
        modalBackgroundColor: ytSurfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
      ),
    );
  }
}
