import 'package:flutter/material.dart';

class AppTheme {
  static const Color background = Color(0xFF090D16);
  static const Color surface = Color(0xFF131926);
  static const Color surfaceLight = Color(0xFF1E2638);
  
  static const Color primaryCyan = Color(0xFF00E5FF);
  static const Color accentNeon = Color(0xFF00FFCC);
  
  static const Color alertSafe = Color(0xFF00FF66);
  static const Color alertCaution = Color(0xFFFFB800);
  static const Color alertDanger = Color(0xFFFF3366);
  static const Color callAccent = Color(0xFFA855F7);

  static const double minTouchTargetSize = 48.0;
  static const double primaryCtaHeight = 68.0;

  static const TextStyle sectionHeaderStyle = TextStyle(
    color: primaryCyan,
    fontSize: 12,
    fontWeight: FontWeight.w800,
    letterSpacing: 1.2,
  );

  static const TextStyle accessibleBodyStyle = TextStyle(
    color: Colors.white70,
    fontSize: 14,
    height: 1.4,
  );

  static const TextStyle accessibleTitleStyle = TextStyle(
    color: Colors.white,
    fontSize: 16,
    fontWeight: FontWeight.bold,
    height: 1.25,
  );

  static ButtonStyle primaryCtaButtonStyle({
    Color backgroundColor = primaryCyan,
    Color foregroundColor = Colors.black,
  }) {
    return ElevatedButton.styleFrom(
      backgroundColor: backgroundColor,
      foregroundColor: foregroundColor,
      minimumSize: const Size(double.infinity, primaryCtaHeight),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      textStyle: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w900,
        letterSpacing: 1.0,
      ),
    );
  }

  static ButtonStyle secondaryActionButtonStyle({
    Color borderColor = primaryCyan,
    Color foregroundColor = primaryCyan,
  }) {
    return OutlinedButton.styleFrom(
      foregroundColor: foregroundColor,
      minimumSize: const Size(minTouchTargetSize, minTouchTargetSize),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      side: BorderSide(color: borderColor, width: 1.5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      textStyle: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  static ThemeData darkTheme = ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: background,
    colorScheme: const ColorScheme.dark(
      primary: primaryCyan,
      secondary: accentNeon,
      surface: surface,
      error: alertDanger,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: background,
      elevation: 0,
      centerTitle: true,
      titleTextStyle: TextStyle(
        fontFamily: 'sans-serif',
        fontSize: 18,
        fontWeight: FontWeight.bold,
        letterSpacing: 1.5,
        color: primaryCyan,
      ),
    ),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: surfaceLight.withValues(alpha: 0.6),
          width: 1,
        ),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primaryCyan,
        foregroundColor: Colors.black,
        elevation: 6,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        textStyle: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.0,
        ),
      ),
    ),
  );
}
