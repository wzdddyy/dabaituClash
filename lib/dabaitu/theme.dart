import 'package:flutter/material.dart' as material;
import 'package:flutter/material.dart' show Brightness, Color;
import 'package:prism_ui/prism_ui.dart' as prism;

class DaBaiTuColors {
  static const bgTop = Color(0xFF050816);
  static const bgBottom = Color(0xFF0B1026);
  static const primary = Color(0xFF6D5EFC);
  static const secondary = Color(0xFF4AA8FF);
  static const accent = Color(0xFFFF6EA9);
  static const text = Color(0xFFF4F6FF);
  static const muted = Color(0xFF9AA6D4);
  static const success = Color(0xFF3DDC97);
  static const warning = Color(0xFFFFB547);
  static const danger = Color(0xFFFF5C7A);
  static const surface = Color(0xFF111936);
}

prism.ThemeData buildDaBaiTuTheme() {
  final scheme =
      prism.ColorScheme.fromSeed(
        seedColor: DaBaiTuColors.primary,
        brightness: Brightness.dark,
      ).copyWith(
        primary: DaBaiTuColors.primary,
        secondary: DaBaiTuColors.secondary,
        tertiary: DaBaiTuColors.accent,
        surface: DaBaiTuColors.surface,
        onSurface: DaBaiTuColors.text,
        onSurfaceVariant: DaBaiTuColors.muted,
        error: DaBaiTuColors.danger,
      );
  return prism.ThemeData(
    colorScheme: scheme,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: DaBaiTuColors.bgTop,
  );
}

material.ThemeData buildDaBaiTuMaterialTheme() {
  final scheme =
      material.ColorScheme.fromSeed(
        seedColor: DaBaiTuColors.primary,
        brightness: Brightness.dark,
      ).copyWith(
        primary: DaBaiTuColors.primary,
        secondary: DaBaiTuColors.secondary,
        tertiary: DaBaiTuColors.accent,
        surface: DaBaiTuColors.surface,
        onSurface: DaBaiTuColors.text,
        onSurfaceVariant: DaBaiTuColors.muted,
        error: DaBaiTuColors.danger,
      );
  return material.ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: DaBaiTuColors.bgTop,
    canvasColor: DaBaiTuColors.bgTop,
    dividerColor: const Color(0x1FFFFFFF),
    splashFactory: material.NoSplash.splashFactory,
    highlightColor: material.Colors.transparent,
    textSelectionTheme: const material.TextSelectionThemeData(
      cursorColor: DaBaiTuColors.secondary,
      selectionColor: Color(0x554AA8FF),
      selectionHandleColor: DaBaiTuColors.secondary,
    ),
    textButtonTheme: material.TextButtonThemeData(
      style: material.TextButton.styleFrom(
        foregroundColor: DaBaiTuColors.secondary,
      ),
    ),
    progressIndicatorTheme: const material.ProgressIndicatorThemeData(
      color: DaBaiTuColors.secondary,
      linearTrackColor: Color(0x1FFFFFFF),
    ),
  );
}
