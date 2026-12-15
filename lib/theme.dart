import 'package:flutter/material.dart';

/// 5 сбалансированных цветовых схем с высокой контрастностью.
enum AppThemeKind { emerald, graphite, daylight, amber, ocean }

extension AppThemeKindLabel on AppThemeKind {
  String get label => switch (this) {
    AppThemeKind.emerald => 'Тёмно-изумрудная',
    AppThemeKind.graphite => 'Графитовая синяя',
    AppThemeKind.daylight => 'Светлая дневная',
    AppThemeKind.amber => 'Индустриальная янтарная',
    AppThemeKind.ocean => 'Ночной океан',
  };
}

/// Подбор цветов для темы.
class _ThemeColors {
  final Color seed;
  final Color surface;
  final Color canvas;
  final Color card;

  const _ThemeColors({
    required this.seed,
    required this.surface,
    required this.canvas,
    required this.card,
  });
}

/// Перечисление всех доступных тем.
final Map<AppThemeKind, _ThemeColors> _themeColors = {
  AppThemeKind.emerald: const _ThemeColors(
    seed: Color(0xFF00BFA5),
    surface: Color(0xFF121A1E),
    canvas: Color(0xFF0B1013),
    card: Color(0xFF172126),
  ),
  AppThemeKind.graphite: const _ThemeColors(
    seed: Color(0xFF3B82F6),
    surface: Color(0xFF1F2937),
    canvas: Color(0xFF111827),
    card: Color(0xFF1F2937),
  ),
  AppThemeKind.daylight: const _ThemeColors(
    seed: Color(0xFF00BFA5),
    surface: Color(0xFFFAFAFA),
    canvas: Color(0xFFFFFFFF),
    card: Color(0xFFFFFFFF),
  ),
  AppThemeKind.amber: const _ThemeColors(
    seed: Color(0xFFF59E0B),
    surface: Color(0xFF1E1A10),
    canvas: Color(0xFF141008),
    card: Color(0xFF1E1A10),
  ),
  AppThemeKind.ocean: const _ThemeColors(
    seed: Color(0xFF06B6D4),
    surface: Color(0xFF0F172A),
    canvas: Color(0xFF080B13),
    card: Color(0xFF0F172A),
  ),
};

/// Современная тёмная тема Material 3 с поддержкой 5 цветовых схем.
class AppTheme {
  AppTheme._();

  static ThemeData _buildTheme(_ThemeColors colors, Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: colors.seed,
      brightness: brightness,
      surface: colors.surface,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: colors.canvas,
      appBarTheme: AppBarTheme(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: brightness == Brightness.light
            ? const Color(0xFFF0F0F0)
            : const Color(0xFF1C262B),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outline.withValues(alpha: 0.3)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outline.withValues(alpha: 0.3)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.seed, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      splashFactory: InkSparkle.splashFactory,
    );
  }

  /// Тема по индексу из AppSettings.themeIndex.
  static ThemeData fromIndex(int index) {
    final kind = AppThemeKind.values[index % AppThemeKind.values.length];
    final brightness = kind == AppThemeKind.daylight
        ? Brightness.light
        : Brightness.dark;
    return _buildTheme(_themeColors[kind]!, brightness);
  }

  /// Light-вариант темы дневной схемы (для AppThemeKind.daylight).
  static ThemeData lightFromIndex(int index) {
    final kind = AppThemeKind.values[index % AppThemeKind.values.length];
    if (kind == AppThemeKind.daylight) {
      return _buildTheme(_themeColors[kind]!, Brightness.light);
    }
    return _buildTheme(_themeColors[kind]!, Brightness.dark);
  }
}

/// Цвет карточки в зависимости от темы (для виджетов, где нужна константа).
abstract final class AppThemeCard {
  static Color color(AppThemeKind kind) {
    switch (kind) {
      case AppThemeKind.emerald:
        return const Color(0xFF172126);
      case AppThemeKind.graphite:
        return const Color(0xFF1F2937);
      case AppThemeKind.daylight:
        return const Color(0xFFFFFFFF);
      case AppThemeKind.amber:
        return const Color(0xFF1E1A10);
      case AppThemeKind.ocean:
        return const Color(0xFF0F172A);
    }
  }
}
