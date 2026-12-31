import 'package:flutter/material.dart';

import 'package:google_fonts/google_fonts.dart';
import 'app_page_transitions.dart';

class AppTheme {
  // AnimeTube visual system. Legacy yt* names are kept to avoid duplicating
  // color decisions throughout widgets while the brand moves beyond YouTube.
  static const Color ytBackground = Color(0xFF0A0D14);
  static const Color ytSurface = Color(0xFF121620);
  static const Color ytSurfaceElevated = Color(0xFF1A202E);
  static const Color ytBorder = Color(0xFF252D3F);
  static const Color glassSurface = Color(0xDB121620);
  static const Color glassChrome = Color(0xEB0E121B);
  static const Color glassBorder = Color(0x4D5B6B88);
  static const Color glassHighlight = Color(0x268DA2C2);
  static const Color ytRed = Color(0xFFFF4769);
  static const Color ytRedDark = Color(0xFFE12D53);
  static const Color brandPurple = Color(0xFFA78BFA);
  static const Color brandCyan = Color(0xFF4DD9E8);
  static const Color brandGold = Color(0xFFFFD166);
  static const Color success = Color(0xFF34D399);

  static const Color ytTextPrimary = Color(0xFFF8FAFC);
  static const Color ytTextSecondary = Color(0xFF94A3B8);
  static const Color ytTextTertiary = Color(0xFF64748B);

  static const Color ytChipBackground = Color(0xFF161B26);
  static const Color ytChipSelected = ytRed;
  static const Color ytChipSelectedText = Colors.white;

  static ThemeData get darkTheme => buildDarkTheme();

  static ThemeData buildDarkTheme({
    bool highContrast = false,
    bool largeTouchTargets = false,
  }) {
    final base = ThemeData(brightness: Brightness.dark, useMaterial3: true);
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: highContrast ? Colors.black : ytBackground,
      primaryColor: ytRed,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: AppPageTransitions(),
          TargetPlatform.windows: AppPageTransitions(),
          TargetPlatform.linux: AppPageTransitions(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      colorScheme: ColorScheme.dark(
        primary: ytRed,
        secondary: brandPurple,
        tertiary: brandCyan,
        surface: ytSurface,
        surfaceContainer: ytSurface,
        surfaceContainerHigh: ytSurfaceElevated,
        onPrimary: Colors.white,
        onSurface: ytTextPrimary,
        outline: highContrast ? Color(0xFF8491A8) : ytBorder,
      ),
      textTheme: GoogleFonts.plusJakartaSansTextTheme(base.textTheme)
          .apply(bodyColor: ytTextPrimary, displayColor: ytTextPrimary)
          .copyWith(
            headlineSmall: const TextStyle(
              color: ytTextPrimary,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.7,
            ),
            titleLarge: const TextStyle(
              color: ytTextPrimary,
              fontSize: 19,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.35,
            ),
            titleMedium: const TextStyle(
              color: ytTextPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
            bodyLarge: const TextStyle(
              color: ytTextPrimary,
              fontSize: 15,
              height: 1.45,
            ),
            bodyMedium: const TextStyle(
              color: ytTextSecondary,
              fontSize: 13,
              height: 1.4,
            ),
            bodySmall: const TextStyle(
              color: ytTextTertiary,
              fontSize: 11,
              height: 1.35,
            ),
          ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: ytTextPrimary),
        titleTextStyle: TextStyle(
          color: ytTextPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w800,
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: ytBackground,
        selectedItemColor: ytRed,
        unselectedItemColor: ytTextSecondary,
        type: BottomNavigationBarType.fixed,
        elevation: 8,
        selectedLabelStyle: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w500,
        ),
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
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: ytBorder, width: 0.7),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: glassChrome,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: glassChrome,
        modalBackgroundColor: glassChrome,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: ytSurfaceElevated,
        hintStyle: const TextStyle(color: ytTextTertiary),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: ytBorder, width: 0.7),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: ytRed, width: 1.2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: ytRed,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: ytRed,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(48, 48),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ytTextPrimary,
          side: const BorderSide(color: ytBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: ytSurfaceElevated,
        contentTextStyle: const TextStyle(color: ytTextPrimary),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 72,
        backgroundColor: Colors.transparent,
        indicatorColor: ytRed.withValues(alpha: 0.16),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            color: states.contains(WidgetState.selected)
                ? ytTextPrimary
                : ytTextTertiary,
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? ytRed
                : ytTextSecondary,
            size: 23,
          ),
        ),
      ),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: largeTouchTargets
          ? const VisualDensity(horizontal: 1, vertical: 1)
          : VisualDensity.standard,
    );
  }
}
