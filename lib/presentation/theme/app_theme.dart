import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../domain/booking_status.dart';

/// One Material 3 theme for light and dark mode, tuned to feel at home on
/// iOS (Cupertino page transitions and bouncing scroll on every platform).
///
/// Colours come from a seed through `ColorScheme.fromSeed`, which pairs every
/// background role with an "on" role that meets contrast guidelines; widgets
/// only use those pairs, never hard-coded colours.
abstract final class AppTheme {
  static const _seed = Color(0xFF0E7C86); // teal

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: brightness,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        centerTitle: true,
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        scrolledUnderElevation: 1,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      chipTheme: const ChipThemeData(showCheckmark: false),
    );
  }
}

/// Background / foreground pair for a booking status chip.
extension BookingStatusColors on BookingStatus {
  (Color background, Color foreground) colors(ColorScheme scheme) =>
      switch (this) {
        BookingStatus.pending => (
          scheme.tertiaryContainer,
          scheme.onTertiaryContainer,
        ),
        BookingStatus.confirmed => (
          scheme.primaryContainer,
          scheme.onPrimaryContainer,
        ),
        BookingStatus.inProgress => (
          scheme.secondaryContainer,
          scheme.onSecondaryContainer,
        ),
        BookingStatus.completed => (
          scheme.surfaceContainerHighest,
          scheme.onSurface,
        ),
        BookingStatus.cancelled => (
          scheme.errorContainer,
          scheme.onErrorContainer,
        ),
      };
}

/// Shared spacing so screens line up.
abstract final class Gaps {
  static const xs = SizedBox(height: 4, width: 4);
  static const sm = SizedBox(height: 8, width: 8);
  static const md = SizedBox(height: 16, width: 16);
  static const lg = SizedBox(height: 24, width: 24);
}

/// Width breakpoints. iPad portrait is 768+ points wide.
abstract final class Breakpoints {
  /// From here the app shows a navigation rail and list-detail split.
  static const expanded = 700.0;

  static bool isExpanded(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= expanded;
}
