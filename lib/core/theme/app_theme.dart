import 'package:flutter/material.dart';

class AppTheme {
  AppTheme._();

  // Palette trích xuất trực tiếp từ thiết kế Figma FLEETGO
  static const Color background = Color(0xFFF3F6F2);
  static const Color surfaceBg = background;
  static const Color forestDark = Color(0xFF173B2C);
  static const Color forestMedium = Color(0xFF28503E);
  static const Color primaryColor = forestDark;
  static const Color secondaryColor = Color(0xFF285A3D);
  static const Color limeAccent = Color(0xFFD9FB88);
  static const Color limeSoftText = Color(0xFFE0FFB4);

  static const Color textPrimary = Color(0xFF142D24);
  static const Color textEyebrow = Color(0xFF386248);
  static const Color textMuted = Color(0xFF52675D);
  static const Color heroMutedText = Color(0xFFD7E9DD);
  static const Color heroLabelText = Color(0xFFBFE2CD);

  static const Color softGreenBg = Color(0xFFE8F3E9);
  static const Color softGreenText = Color(0xFF285A3D);
  static const Color segmentedBg = Color(0xFFE5EDE6);

  static const Color amberBg = Color(0xFFFFF0CD);
  static const Color amberText = Color(0xFF714E10);
  static const Color accentAmber = Color(0xFFF59E0B);

  static const Color neutralBg = Color(0xFFEDF0F3);
  static const Color neutralText = Color(0xFF455867);
  static const Color dangerRed = Color(0xFFDC2626);

  static ThemeData get lightTheme {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: forestDark,
      primary: forestDark,
      secondary: limeAccent,
      surface: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: background,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: forestDark, width: 1.2),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: limeAccent,
          foregroundColor: textPrimary,
          elevation: 0,
          textStyle: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: limeAccent,
        foregroundColor: textPrimary,
        elevation: 1,
      ),
    );
  }
}
