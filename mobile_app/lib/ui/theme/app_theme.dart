import 'package:material_ui/material_ui.dart';

class AppTheme {
  static const Color background = Color(0xFF090D16);
  static const Color surface = Color(0xFF131926);
  static const Color surfaceLight = Color(0xFF1E2638);
  
  static const Color primaryCyan = Color(0xFF00E5FF);
  static const Color accentNeon = Color(0xFF00FFCC);
  
  static const Color alertSafe = Color(0xFF00FF66);
  static const Color alertCaution = Color(0xFFFFB800);
  static const Color alertDanger = Color(0xFFFF3366);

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
