import 'package:flutter/material.dart';

import '../domain/alerts.dart';

/// The look of the app: someone in a CHA office or on a dock, checking a
/// phone between calls. Large numbers, colour that means something, nothing
/// decorative.
class AppTheme {
  AppTheme._();

  /// The one brand colour: container rust.
  static const Color accent = Color(0xFF9A3412);

  static const double tapTarget = 52;

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
    );
    final base = ThemeData(colorScheme: scheme, useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        centerTitle: false,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, tapTarget),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, tapTarget),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
        isDense: true,
      ),
      cardTheme: const CardThemeData(margin: EdgeInsets.zero),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// Background and foreground for an alert level, readable in both themes.
  static (Color, Color) levelColors(AlertLevel level, ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    switch (level) {
      case AlertLevel.charging:
        return dark
            ? (const Color(0xFF7F1D1D), Colors.white)
            : (const Color(0xFFB91C1C), Colors.white);
      case AlertLevel.lastDay:
        return dark
            ? (const Color(0xFF9A3412), Colors.white)
            : (const Color(0xFFC2410C), Colors.white);
      case AlertLevel.urgent:
        return dark
            ? (const Color(0xFF78350F), const Color(0xFFFFEDD5))
            : (const Color(0xFFFFEDD5), const Color(0xFF7C2D12));
      case AlertLevel.soon:
        return dark
            ? (const Color(0xFF713F12), const Color(0xFFFEF9C3))
            : (const Color(0xFFFEF9C3), const Color(0xFF713F12));
      case AlertLevel.calm:
        return dark
            ? (const Color(0xFF14532D), const Color(0xFFDCFCE7))
            : (const Color(0xFFDCFCE7), const Color(0xFF14532D));
      case AlertLevel.waiting:
      case AlertLevel.closed:
        return (scheme.surfaceContainerHighest, scheme.onSurfaceVariant);
    }
  }
}
