import 'package:flutter/material.dart';

/// Tactile Graphite — calm, high-contrast assistive hardware theme.
/// Designed for clear readability, accessible touch targets, and zero neon glare.
class AppTheme {
  // Neutral Charcoal Surfaces
  static const Color background = Color(0xFF0E1114);
  static const Color surface = Color(0xFF171C21);
  static const Color surfaceLight = Color(0xFF222830);
  static const Color borderSubtle = Color(0xFF2E3640);

  // Typography Neutrals
  static const Color textPrimary = Color(0xFFF4F6F8);
  static const Color textSecondary = Color(0xFFA3B0BE);
  static const Color textMuted = Color(0xFF74818F);

  // Calibrated Accents
  static const Color primary = Color(0xFF4F9CF9);
  static const Color accent = Color(0xFF2DD4BF);

  // Backwards-compatible aliases used across existing screens/tests
  static const Color primaryCyan = primary;
  static const Color accentNeon = accent;

  // Semantic WCAG-Calibrated Status Colors
  static const Color alertSafe = Color(0xFF22C55E);
  static const Color alertCaution = Color(0xFFF59E0B);
  static const Color alertDanger = Color(0xFFEF4444);
  static const Color callAccent = Color(0xFF8B5CF6);

  // Spacing & Touch Target Constants
  static const double minTouchTargetSize = 48.0;
  static const double primaryCtaHeight = 68.0;

  static const TextStyle screenTitleStyle = TextStyle(
    color: textPrimary,
    fontSize: 18,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.2,
  );

  static const TextStyle sectionHeaderStyle = TextStyle(
    color: textSecondary,
    fontSize: 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.6,
  );

  static const TextStyle accessibleBodyStyle = TextStyle(
    color: textSecondary,
    fontSize: 14,
    height: 1.45,
  );

  static const TextStyle accessibleTitleStyle = TextStyle(
    color: textPrimary,
    fontSize: 16,
    fontWeight: FontWeight.w700,
    height: 1.25,
  );

  static const TextStyle captionStyle = TextStyle(
    color: textMuted,
    fontSize: 12,
    height: 1.35,
  );

  /// Clean tonal rounded-square icon badge used across settings, API, and dashboard cards.
  static Widget iconBadge(
    IconData icon, {
    Color color = primary,
    double size = 40,
    double iconSize = 20,
    double radius = 10,
  }) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: color.withValues(alpha: 0.28), width: 1),
      ),
      child: Icon(icon, color: color, size: iconSize),
    );
  }

  /// Choose readable ink for a given button background color.
  static Color onColorFor(Color backgroundColor) {
    return backgroundColor.computeLuminance() > 0.42
        ? const Color(0xFF0E1114)
        : Colors.white;
  }

  static ButtonStyle primaryCtaButtonStyle({
    Color backgroundColor = primary,
    Color? foregroundColor,
  }) {
    final fg = foregroundColor ?? onColorFor(backgroundColor);
    return ElevatedButton.styleFrom(
      backgroundColor: backgroundColor,
      foregroundColor: fg,
      disabledBackgroundColor: surfaceLight,
      disabledForegroundColor: textMuted,
      minimumSize: const Size(double.infinity, primaryCtaHeight),
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      textStyle: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.2,
      ),
    );
  }

  static ButtonStyle secondaryActionButtonStyle({
    Color borderColor = borderSubtle,
    Color foregroundColor = textPrimary,
  }) {
    return OutlinedButton.styleFrom(
      foregroundColor: foregroundColor,
      backgroundColor: surface,
      minimumSize: const Size(minTouchTargetSize, minTouchTargetSize),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      side: BorderSide(color: borderColor, width: 1.2),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      textStyle: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  static InputDecoration inputDecoration({
    String? labelText,
    String? hintText,
    Widget? prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: labelText,
      labelStyle: const TextStyle(color: textSecondary, fontSize: 13),
      hintText: hintText,
      hintStyle: const TextStyle(color: textMuted, fontSize: 13),
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: surfaceLight,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: borderSubtle),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: borderSubtle),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: primary, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: alertDanger, width: 1.4),
      ),
    );
  }

  static ThemeData darkTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: background,
    dividerColor: borderSubtle,
    colorScheme: const ColorScheme.dark(
      primary: primary,
      onPrimary: Color(0xFF0E1114),
      secondary: accent,
      onSecondary: Color(0xFF0E1114),
      surface: surface,
      onSurface: textPrimary,
      onSurfaceVariant: textSecondary,
      outline: borderSubtle,
      error: alertDanger,
      onError: Colors.white,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: background,
      foregroundColor: textPrimary,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        color: textPrimary,
      ),
      iconTheme: IconThemeData(color: textPrimary),
    ),
    cardTheme: CardThemeData(
      color: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: borderSubtle, width: 1),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: borderSubtle),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: surfaceLight,
      contentTextStyle: const TextStyle(color: textPrimary, fontSize: 13),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: borderSubtle),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surfaceLight,
      labelStyle: const TextStyle(color: textSecondary),
      hintStyle: const TextStyle(color: textMuted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: borderSubtle),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: borderSubtle),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: primary, width: 1.6),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: const Color(0xFF0E1114),
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        textStyle: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: textPrimary,
        side: const BorderSide(color: borderSubtle, width: 1.2),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: surfaceLight,
      selectedColor: primary.withValues(alpha: 0.18),
      side: const BorderSide(color: borderSubtle),
      labelStyle: const TextStyle(color: textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
      secondaryLabelStyle: const TextStyle(color: primary, fontSize: 12, fontWeight: FontWeight.w700),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return primary;
        return textMuted;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return primary.withValues(alpha: 0.28);
        }
        return surfaceLight;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return primary.withValues(alpha: 0.55);
        }
        return borderSubtle;
      }),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: primary,
      inactiveTrackColor: borderSubtle,
      thumbColor: textPrimary,
      overlayColor: primary.withValues(alpha: 0.16),
      trackHeight: 4,
    ),
  );
}
