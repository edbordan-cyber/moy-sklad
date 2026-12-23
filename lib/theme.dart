import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'models/app_settings.dart';

/// Дизайнерские темы оформления в стиле iOS (8 схем с градиентами).
enum AppThemeKind {
  emerald, // Emerald Carbon — тёмный изумруд (по умолчанию, прежняя тема)
  graphite, // Graphite Blue — графитовая синяя
  daylight, // Pure Frost — светлая полупрозрачная iOS
  amber, // Sunset Amber — тёплый графит с янтарём
  ocean, // Deep Ocean — глубокий сине-бирюзовый
  obsidian, // Midnight Obsidian — глубокий тёмный графит с фиолетом
  titanium, // Apple Titanium — холодный титановый градиент
  aurora, // Arctic Aurora — бирюза с фиолетовым сиянием
}

extension AppThemeKindLabel on AppThemeKind {
  String get label => switch (this) {
    AppThemeKind.emerald => 'Emerald Carbon',
    AppThemeKind.graphite => 'Graphite Blue',
    AppThemeKind.daylight => 'Pure Frost',
    AppThemeKind.amber => 'Sunset Amber',
    AppThemeKind.ocean => 'Deep Ocean',
    AppThemeKind.obsidian => 'Midnight Obsidian',
    AppThemeKind.titanium => 'Apple Titanium',
    AppThemeKind.aurora => 'Arctic Aurora',
  };

  String get subtitle => switch (this) {
    AppThemeKind.emerald => 'Тёмный изумруд, тема по умолчанию',
    AppThemeKind.graphite => 'Тёмно-серый фон, синие акценты',
    AppThemeKind.daylight => 'Светлая тема для дневной работы',
    AppThemeKind.amber => 'Тёплый тёмный фон, янтарные акценты',
    AppThemeKind.ocean => 'Глубокий тёмно-синий с бирюзой',
    AppThemeKind.obsidian => 'Почти чёрный графит с фиолетовым свечением',
    AppThemeKind.titanium => 'Холодный серебристо-титановый градиент',
    AppThemeKind.aurora => 'Бирюза и фиолет полярного сияния',
  };
}

/// Статусные цвета, читаемые и на светлом, и на тёмном фоне.
extension AppStatusColors on ColorScheme {
  bool get _light => brightness == Brightness.light;
  Color get success =>
      _light ? const Color(0xFF15803D) : const Color(0xFF69F0AE);
  Color get warning =>
      _light ? const Color(0xFFB45309) : const Color(0xFFFFD740);
  Color get info => _light ? const Color(0xFF0369A1) : const Color(0xFF40C4FF);
  Color get danger => _light ? error : const Color(0xFFFF5252);
}

/// Цвета темы: база для ColorScheme + градиент (фон/шапка/карточки папок).
class _ThemeColors {
  final Color seed;
  final Color surface;
  final Color canvas;
  final Color card;

  /// Начало и конец фирменного градиента темы.
  final Color gradientStart;
  final Color gradientEnd;

  const _ThemeColors({
    required this.seed,
    required this.surface,
    required this.canvas,
    required this.card,
    required this.gradientStart,
    required this.gradientEnd,
  });
}

final Map<AppThemeKind, _ThemeColors> _themeColors = {
  AppThemeKind.emerald: const _ThemeColors(
    seed: Color(0xFF00BFA5),
    surface: Color(0xFF121A1E),
    canvas: Color(0xFF0B1013),
    card: Color(0xFF172126),
    gradientStart: Color(0xFF0E2A24),
    gradientEnd: Color(0xFF00BFA5),
  ),
  AppThemeKind.graphite: const _ThemeColors(
    seed: Color(0xFF3B82F6),
    surface: Color(0xFF1F2937),
    canvas: Color(0xFF111827),
    card: Color(0xFF1F2937),
    gradientStart: Color(0xFF16233C),
    gradientEnd: Color(0xFF3B82F6),
  ),
  AppThemeKind.daylight: const _ThemeColors(
    seed: Color(0xFF0E9F8A),
    surface: Color(0xFFF2F4F7),
    canvas: Color(0xFFFFFFFF),
    card: Color(0xFFFFFFFF),
    gradientStart: Color(0xFFE3F4F0),
    gradientEnd: Color(0xFFBFE9DF),
  ),
  AppThemeKind.amber: const _ThemeColors(
    seed: Color(0xFFF59E0B),
    surface: Color(0xFF1E1A10),
    canvas: Color(0xFF141008),
    card: Color(0xFF1E1A10),
    gradientStart: Color(0xFF33240D),
    gradientEnd: Color(0xFFF59E0B),
  ),
  AppThemeKind.ocean: const _ThemeColors(
    seed: Color(0xFF06B6D4),
    surface: Color(0xFF0F172A),
    canvas: Color(0xFF080B13),
    card: Color(0xFF0F172A),
    gradientStart: Color(0xFF082F3A),
    gradientEnd: Color(0xFF06B6D4),
  ),
  AppThemeKind.obsidian: const _ThemeColors(
    seed: Color(0xFF8B7CF6),
    surface: Color(0xFF17171F),
    canvas: Color(0xFF0B0B10),
    card: Color(0xFF17171F),
    gradientStart: Color(0xFF1C1830),
    gradientEnd: Color(0xFF6D5DF0),
  ),
  AppThemeKind.titanium: const _ThemeColors(
    seed: Color(0xFF9DB4C8),
    surface: Color(0xFF232B33),
    canvas: Color(0xFF161C21),
    card: Color(0xFF232B33),
    gradientStart: Color(0xFF3A4652),
    gradientEnd: Color(0xFF9DB4C8),
  ),
  AppThemeKind.aurora: const _ThemeColors(
    seed: Color(0xFF2DD4BF),
    surface: Color(0xFF101E24),
    canvas: Color(0xFF0A1418),
    card: Color(0xFF101E24),
    gradientStart: Color(0xFF0D2E33),
    gradientEnd: Color(0xFF8B7CF6),
  ),
};

/// Публичный доступ к цветам темы для настроек/превью.
_ThemeColors themeColors(AppThemeKind kind) => _themeColors[kind]!;

extension AppThemeKindGradient on AppThemeKind {
  Color get gradientStart => _themeColors[this]!.gradientStart;
  Color get gradientEnd => _themeColors[this]!.gradientEnd;
}

/// Темы Материал 3 в эстетике iOS: мягкие карточки (20 px), тонкие границы,
/// стеклянные панели задаются градиентами шапок и нижней навигации.
class AppTheme {
  AppTheme._();

  static _ThemeColors themeColors(AppThemeKind kind) => _themeColors[kind]!;

  /// Цвет фона пресета (для превью и редактора тем).
  static Color canvasOf(AppThemeKind kind) => _themeColors[kind]!.canvas;

  /// Относительная яркость (WCAG) для расчёта контраста.
  static double luminance(Color color) {
    double channel(double v) =>
        v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * channel(color.r) +
        0.7152 * channel(color.g) +
        0.0722 * channel(color.b);
  }

  /// Контраст двух цветов по WCAG 2.1 (1.0–21.0).
  static double contrastRatio(Color a, Color b) {
    final la = luminance(a);
    final lb = luminance(b);
    final hi = math.max(la, lb);
    final lo = math.min(la, lb);
    return (hi + 0.05) / (lo + 0.05);
  }

  /// Читаемый цвет текста/иконок поверх [background] (чёрный или белый).
  static Color onColor(Color background) =>
      contrastRatio(background, const Color(0xFFFFFFFF)) >=
              contrastRatio(background, const Color(0xFF000000))
          ? const Color(0xFFFFFFFF)
          : const Color(0xFF000000);

  /// Эффективный фон приложения (декорация) по настройкам, либо null,
  /// если используется стандартный фон темы.
  static BoxDecoration? backgroundDecoration(
    AppSettings settings, {
    Brightness brightness = Brightness.dark,
  }) {
    var kind = kindFromIndex(settings.themeIndex);
    if (brightness == Brightness.dark && kind == AppThemeKind.daylight) {
      kind = AppThemeKind.emerald;
    }
    Color adapt(Color c) =>
        brightness == Brightness.light && luminance(c) < 0.5
            ? Color.lerp(c, const Color(0xFFFFFFFF), 0.85)!
            : c;
    final colors = _themeColors[kind]!;
    final start = settings.gradientStartColor != null
        ? Color(settings.gradientStartColor!)
        : null;
    final end = settings.gradientEndColor != null
        ? Color(settings.gradientEndColor!)
        : null;
    if (settings.backgroundGradient) {
      final startColor = start ?? colors.gradientStart;
      final endColor = end ?? colors.gradientEnd;
      final midColor = settings.gradientMidColor != null
          ? Color(settings.gradientMidColor!)
          : colors.seed;
      final useThree = settings.backgroundGradientColorCount >= 3;
      final gradientColors = useThree
          ? [adapt(startColor), adapt(midColor), adapt(endColor)]
          : [adapt(startColor), adapt(endColor)];
      final stops = useThree ? const [0.0, 0.5, 1.0] : null;
      if (settings.backgroundGradientKind == 1) {
        return BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 1.2,
            colors: gradientColors,
            stops: stops,
          ),
        );
      }
      final (begin, finish) = gradientAlignment(settings.gradientDirection);
      return BoxDecoration(
        gradient: LinearGradient(
          begin: begin,
          end: finish,
          colors: gradientColors,
          stops: stops,
        ),
      );
    }
    if (start != null) return BoxDecoration(color: adapt(start));
    return null;
  }

  static AppThemeKind kindFromIndex(int index) =>
      AppThemeKind.values[index % AppThemeKind.values.length];

  /// Направления градиента: 0 — сверху вниз, 1 — слева направо,
  /// 2 — диагональ ↘, 3 — снизу вверх, 4 — диагональ ↙.
  static (Alignment, Alignment) gradientAlignment(int direction) =>
      switch (direction) {
        0 => (Alignment.topCenter, Alignment.bottomCenter),
        1 => (Alignment.centerLeft, Alignment.centerRight),
        3 => (Alignment.bottomCenter, Alignment.topCenter),
        4 => (Alignment.topRight, Alignment.bottomLeft),
        _ => (Alignment.topLeft, Alignment.bottomRight),
      };

  /// Градиент темы. Пользовательские цвета/направление не изменяют
  /// предустановленные темы — они применяются только когда переданы явно.
  static LinearGradient gradient(
    AppThemeKind kind, {
    int? accentColor,
    int? direction,
    int? startColor,
    int? endColor,
  }) {
    final c = _themeColors[kind]!;
    final (begin, finish) = gradientAlignment(direction ?? 2);
    return LinearGradient(
      begin: begin,
      end: finish,
      colors: [
        startColor != null ? Color(startColor) : c.gradientStart,
        endColor != null
            ? Color(endColor)
            : (accentColor != null ? Color(accentColor) : c.gradientEnd),
      ],
    );
  }

  /// Декорация плиток папок/карточек по пользовательским настройкам.
  /// Дефолты настроек (градиент выкл., прозрачность 1.0, тень 0) возвращают
  /// ровно прежний вид: базовый цвет вызывающего с его исходной альфой.
  static BoxDecoration tileDecoration({
    required AppSettings settings,
    required ColorScheme scheme,
    required Color baseColor,
    required Color fallbackBorderColor,
    double borderWidth = 1,
    BorderRadius borderRadius = const BorderRadius.all(
      Radius.circular(16),
    ),
  }) {
    final opacity = settings.cardOpacity.clamp(0.05, 1.0);
    final useGradient =
        settings.cardGradientEnabled &&
        (settings.cardGradientStartColor != null ||
            settings.cardGradientEndColor != null);
    Gradient? gradient;
    Color? solidColor;
    if (useGradient) {
      final (begin, finish) = gradientAlignment(settings.gradientDirection);
      final startArgb =
          settings.cardGradientStartColor ?? settings.surfaceColor;
      final endArgb = settings.cardGradientEndColor ?? settings.accentColor;
      gradient = LinearGradient(
        begin: begin,
        end: finish,
        colors: [
          Color(startArgb ?? baseColor.toARGB32()).withAlpha(
            (opacity * 255).round().clamp(0, 255),
          ),
          Color(endArgb ?? scheme.primary.toARGB32()).withAlpha(
            (opacity * 255).round().clamp(0, 255),
          ),
        ],
      );
    } else {
      solidColor = baseColor.withAlpha(
        (baseColor.a * opacity * 255).round().clamp(0, 255),
      );
    }
    final intensity = settings.cardShadowIntensity.clamp(0.0, 2.0);
    final glowColor = settings.accentColor != null
        ? Color(settings.accentColor!)
        : scheme.primary;
    return BoxDecoration(
      gradient: gradient,
      color: solidColor,
      borderRadius: borderRadius,
      border: Border.all(
        color: settings.cardBorderColor != null
            ? Color(settings.cardBorderColor!)
            : fallbackBorderColor,
        width: borderWidth,
      ),
      boxShadow: intensity <= 0
          ? null
          : [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: (0.25 * intensity).clamp(0.0, 0.6),
                ),
                blurRadius: 12 * intensity,
                offset: Offset(0, 4 * intensity),
              ),
              BoxShadow(
                color: glowColor.withValues(
                  alpha: (0.16 * intensity).clamp(0.0, 0.35),
                ),
                blurRadius: 18 * intensity,
                spreadRadius: -4,
              ),
            ],
    );
  }

  static ThemeData _buildTheme(
    _ThemeColors colors,
    Brightness brightness, {
    int? accentColor,
    int? surfaceColor,
    int? buttonColor,
    int? textColor,
    int? textSecondaryColor,
    bool transparentScaffoldBackground = false,
  }) {
    final isLight = brightness == Brightness.light;
    final scheme = ColorScheme.fromSeed(
      seedColor: accentColor != null ? Color(accentColor) : colors.seed,
      brightness: brightness,
      surface: surfaceColor != null ? Color(surfaceColor) : colors.surface,
    ).copyWith(
      primary: accentColor != null ? Color(accentColor) : null,
      onSurface: textColor != null ? Color(textColor) : null,
      onSurfaceVariant:
          textSecondaryColor != null ? Color(textSecondaryColor) : null,
    );
    final effectiveSurface =
        surfaceColor != null ? Color(surfaceColor) : colors.surface;
    final effectiveButton =
        buttonColor != null ? Color(buttonColor) : scheme.primary;
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      // При пользовательском фоне (градиент/сплошной) фон Scaffold делаем
      // прозрачным — градиент рисует MaterialApp builder (см. main.dart).
      scaffoldBackgroundColor:
          transparentScaffoldBackground ? Colors.transparent : colors.canvas,
      appBarTheme: AppBarTheme(
        backgroundColor: effectiveSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),
      // iOS-карточки: радиус 20, тонкая полупрозрачная граница, без тени.
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: surfaceColor != null ? Color(surfaceColor) : null,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: scheme.outline.withValues(alpha: isLight ? 0.18 : 0.25),
          ),
        ),
      ),
      textTheme: const TextTheme(
        headlineSmall: TextStyle(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        titleLarge: TextStyle(fontWeight: FontWeight.w700, letterSpacing: -0.3),
        titleMedium: TextStyle(
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
        labelLarge: TextStyle(fontWeight: FontWeight.w600),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isLight ? const Color(0xFFF0F2F5) : const Color(0xFF1C262B),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: scheme.outline.withValues(alpha: 0.3)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: scheme.outline.withValues(alpha: 0.3)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: effectiveButton,
            width: 1.5,
          ),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          backgroundColor: buttonColor != null ? Color(buttonColor) : null,
          foregroundColor:
              buttonColor != null ? onColor(Color(buttonColor)) : null,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: effectiveSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: effectiveSurface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      splashFactory: InkSparkle.splashFactory,
    );
  }

  /// Тема по индексу из AppSettings.themeIndex (+ необязательный акцентный цвет).
  static ThemeData fromIndex(int index, {int? accentColor}) {
    final kind = kindFromIndex(index);
    final brightness = kind == AppThemeKind.daylight
        ? Brightness.light
        : Brightness.dark;
    return _buildTheme(
      _themeColors[kind]!,
      brightness,
      accentColor: accentColor,
    );
  }

  /// Полная тема из настроек пользователя (акцент, карточки, кнопки, текст, фон).
  /// [brightness] задаёт светлый/тёмный режим приложения (themeMode),
  /// при этом палитра (акцент/градиент) берётся из выбранной темы.
  static ThemeData fromSettings(
    AppSettings settings, {
    Brightness? brightness,
  }) {
    final kind = kindFromIndex(settings.themeIndex);
    final effectiveBrightness = brightness ??
        (kind == AppThemeKind.daylight ? Brightness.light : Brightness.dark);
    final hasCustomBackground = backgroundDecoration(settings) != null;
    final isLight = effectiveBrightness == Brightness.light;
    final colors = isLight
        ? _themeColors[AppThemeKind.daylight]!
        : _themeColors[kind == AppThemeKind.daylight
            ? AppThemeKind.emerald
            : kind]!;
    // Свои цвета поверхностей и текста применяются только в том режиме,
    // где они читаемы: тёмная карточка не должна попасть в светлую тему.
    final surface = settings.surfaceColor != null &&
            (luminance(Color(settings.surfaceColor!)) > 0.4) == isLight
        ? settings.surfaceColor
        : null;
    final background = surface != null ? Color(surface) : colors.surface;
    int? readable(int? argb) =>
        argb != null && contrastRatio(Color(argb), background) >= 3
            ? argb
            : null;
    return _buildTheme(
      colors,
      effectiveBrightness,
      accentColor: settings.accentColor,
      surfaceColor: surface,
      buttonColor: settings.buttonColor,
      textColor: readable(settings.textColor),
      textSecondaryColor: readable(settings.textSecondaryColor),
      transparentScaffoldBackground: hasCustomBackground,
    );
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
      case AppThemeKind.obsidian:
        return const Color(0xFF17171F);
      case AppThemeKind.titanium:
        return const Color(0xFF232B33);
      case AppThemeKind.aurora:
        return const Color(0xFF101E24);
    }
  }
}

/// Палитра акцентных цветов для настроек (ARGB).
const List<int> kAccentPalette = [
  0xFF00BFA5, // изумруд
  0xFF3B82F6, // синий
  0xFF06B6D4, // циан
  0xFF8B7CF6, // фиолет
  0xFFF59E0B, // янтарь
  0xFFF43F5E, // розовый/красный
  0xFF22C55E, // зелёный
  0xFF9DB4C8, // титан
  0xFFEC4899, // фуксия
  0xFFFF6B35, // оранжевый
];
