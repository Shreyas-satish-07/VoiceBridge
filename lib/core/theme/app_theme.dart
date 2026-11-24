import 'package:material_ui/material_ui.dart';

/// Centralized visual identity and accessible theme configuration for VoiceBridge
/// adhering to Material 3 and accessibility guidelines (WCAG AAA/AA).
class AppTheme {
  AppTheme._();

  // 8 dp spacing system conventions
  static const double spacingXSmall = 4.0;
  static const double spacingSmall = 8.0;
  static const double spacingMedium = 16.0;
  static const double spacingLarge = 24.0;
  static const double spacingXLarge = 32.0;

  // Minimum touch target dimension according to WCAG guidelines (at least 48x48 dp)
  static const double minTouchTargetSize = 48.0;

  // Centralized Visual Identity Palette
  static const Color primaryNavy = Color(0xFF102A43);
  static const Color secondaryTeal = Color(0xFF00796B);
  static const Color background = Color(0xFFF8FAFC);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color primaryText = Color(0xFF182230);
  static const Color secondaryText = Color(0xFF475569);
  static const Color border = Color(0xFFCBD5E1);
  static const Color error = Color(0xFFB91C1C);

  // High-contrast text on colored surfaces
  static const Color onPrimaryNavy = Color(0xFFFFFFFF);
  static const Color onSecondaryTeal = Color(0xFFFFFFFF);
  static const Color onError = Color(0xFFFFFFFF);
  static const Color headerSubtitle = Color(0xFFE2E8F0);

  /// Centralized Material 3 Theme
  static ThemeData get theme {
    final ColorScheme colorScheme = const ColorScheme(
      brightness: Brightness.light,
      primary: primaryNavy,
      onPrimary: onPrimaryNavy,
      secondary: secondaryTeal,
      onSecondary: onSecondaryTeal,
      surface: surface,
      onSurface: primaryText,
      onSurfaceVariant: secondaryText,
      outline: border,
      error: error,
      onError: onError,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
      appBarTheme: const AppBarTheme(
        backgroundColor: primaryNavy,
        foregroundColor: onPrimaryNavy,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: onPrimaryNavy,
          fontSize: 22,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.5,
        ),
      ),
      textTheme: const TextTheme(
        headlineLarge: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.bold,
          color: primaryText,
          height: 1.3,
        ),
        headlineMedium: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.bold,
          color: primaryText,
          height: 1.3,
        ),
        titleLarge: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: primaryText,
          height: 1.3,
        ),
        titleMedium: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: primaryText,
          height: 1.3,
        ),
        bodyLarge: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.normal,
          color: primaryText,
          height: 1.5,
        ),
        bodyMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.normal,
          color: secondaryText,
          height: 1.5,
        ),
        labelLarge: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.5,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: border, width: 1.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(minTouchTargetSize, minTouchTargetSize),
          side: const BorderSide(color: border, width: 1.5),
          padding: const EdgeInsets.symmetric(
            horizontal: spacingMedium,
            vertical: spacingSmall,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(minTouchTargetSize, minTouchTargetSize),
          backgroundColor: primaryNavy,
          foregroundColor: onPrimaryNavy,
          padding: const EdgeInsets.symmetric(
            horizontal: spacingLarge,
            vertical: spacingMedium,
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }
}
