enum RingtoneKind { alarm, ringtone, notification, file }

extension RingtoneKindLabel on RingtoneKind {
  String get label => switch (this) {
    RingtoneKind.alarm => 'Системный будильник',
    RingtoneKind.ringtone => 'Системный рингтон',
    RingtoneKind.notification => 'Системное уведомление',
    RingtoneKind.file => 'Свой аудиофайл',
  };
}



/// Режим темы приложения: 0 — системная, 1 — светлая, 2 — тёмная.
enum AppThemeModeSetting { system, light, dark }

extension AppThemeModeSettingLabel on AppThemeModeSetting {
  String get label => switch (this) {
        AppThemeModeSetting.system => 'Системная',
        AppThemeModeSetting.light => 'Светлая',
        AppThemeModeSetting.dark => 'Тёмная',
      };
}

/// Настройки оповещений и оформления. Хранятся в той же БД, поэтому попадают в бэкап.
class AppSettings {
  final RingtoneKind ringtone;

  /// Имя файла во внутренней папке sounds (только для RingtoneKind.file).
  final String? soundFile;

  /// Индекс выбранной цветовой темы (0–7, см. AppThemeKind в theme.dart).
  final int themeIndex;

  /// Режим темы: 0 — системная, 1 — светлая, 2 — тёмная.
  final int themeMode;

  /// ARGB акцентного цвета интерфейса (null — цвет активной темы).
  final int? accentColor;

  /// Стиль иконок: 0 — контурные (SF Symbols-подобные), 1 — залитые, 2 — двухцветные/градиентные.
  final int iconStyle;

  /// Автоматически копировать теги совместимости от связанных
  /// материалов и изделий при сохранении карточки изделия.
  final bool autoFillCompatibility;

  /// Направление градиента: 0 — сверху вниз, 1 — слева направо, 2 — по диагонали.
  final int gradientDirection;

  /// Пользовательские цвета градиента (ARGB). null — цвет предустановленной темы.
  final int? gradientStartColor;
  final int? gradientEndColor;

  /// Средний (третий) цвет градиента фона (ARGB), используется при
  /// backgroundGradientColorCount == 3. null — акцентный цвет темы.
  final int? gradientMidColor;

  /// Тип градиента фона: 0 — линейный, 1 — радиальный.
  final int backgroundGradientKind;

  /// Число цветов градиента фона: 2 или 3.
  final int backgroundGradientColorCount;

  /// Отображение каталога: 0 — плитка (карточки), 1 — список (компактные строки).
  final int catalogViewMode;

  /// Фильтр каталога: 0 — все, 1 — в наличии, 2 — ниже порога.
  final int catalogFilter;

  /// Сортировка каталога: 0 — по умолчанию, 1 — в наличии → артикул, 2 — артикул, 3 — название.
  final int catalogSort;

  /// Сортировка в селекторе «Изделия каталога» (экран добавления позиции отгрузки):
  /// 0 — по названию (А → Я), 1 — по названию (Я → А), 2 — по артикулу ↑,
  /// 3 — по артикулу ↓, 4 — по наличию (сначала запас > 0).
  final int orderPickerSort;

  /// Режим отображения каталога: 0 — плитка (карточки), 1 — компактный вид,
  /// 2 — список (тонкие строки), 3 — полный текст (без картинок, акцент на читаемости).
  final int catalogDisplayMode;

  /// Компактный вид каталога.
  final bool catalogCompactView;

  /// История: мгновенное обновление списка (true) или ручной режим (false).
  final bool historyAutoRefresh;

  // ---------------------------------------------------------------- интерфейс и рендеринг

  /// Строгий режим: отключает все эффекты (плоский режим, экономия батареи).
  final bool strictMode;

  /// Прозрачность и жидкое стекло (blur). false — плотные матовые поверхности.
  final bool glassEffect;

  /// 3D-рельеф и физика теней. false — плоский 2D без фасок и глубины.
  final bool shadow3d;

  /// Динамические переливы и блики. false — статичное освещение.
  final bool specularHighlights;

  /// Форма плиток иконок: 0 — Squircle (iOS), 1 — Круг (циферблат), 2 — Шестиугольник (гайка).
  final int tileShape;

  /// Профессиональный пресет иконок: 0 — Optical Glass, 1 — Anodized Aluminum,
  /// 2 — Dark Titanium/Carbon, 3 — Soft Depth 3D, 4 — Flat Precision.
  final int iconPreset;

  /// Фон приложения: градиент (true) или однотонный цвет (false).
  /// Цвета фона берутся из gradientStartColor/gradientEndColor.
  final bool backgroundGradient;

  /// Цвет карточек и панелей (ARGB). null — цвет темы.
  final int? surfaceColor;

  /// Цвет кнопок (ARGB). null — акцент темы.
  final int? buttonColor;

  /// Основной цвет текста (ARGB). null — цвет темы.
  final int? textColor;

  /// Второстепенный цвет текста (ARGB). null — цвет темы.
  final int? textSecondaryColor;

  // ---------------------------------------------------------- плитки папок/карточек

  /// Собственный градиент плиток папок и карточек каталога.
  final bool cardGradientEnabled;

  /// Цвета градиента плиток (ARGB). null — цвет темы/карточки.
  final int? cardGradientStartColor;
  final int? cardGradientEndColor;

  /// Цвет обводки плиток (ARGB). null — контур темы.
  final int? cardBorderColor;

  /// Прозрачность плиток (0.3..1.0): эффект стекла поверх фона экранов.
  /// 1.0 — как раньше (альфа базовой поверхности не меняется).
  final double cardOpacity;

  /// Интенсивность тени/свечения плиток (0..2). 0 — без тени, как раньше.
  final double cardShadowIntensity;

  // ---------------------------------------------------------------- снегопад

  /// Анимация падающих снежинок поверх экранов приложения.
  final bool snowEnabled;
  /// Количество снежинок (20..200).
  final double snowCount;
  /// Размер снежинок (2..10).
  final double snowSize;
  /// Скорость падения (0.2..2.0).
  final double snowSpeed;
  /// Прозрачность снежинок (0.1..1.0).
  final double snowOpacity;

  const AppSettings({
    this.ringtone = RingtoneKind.alarm,
    this.soundFile,
    this.themeIndex = 0,
    this.themeMode = 2, // по умолчанию тёмная, как раньше
    this.accentColor,
    this.iconStyle = 0,
    this.autoFillCompatibility = true,
    this.gradientDirection = 2,
    this.gradientStartColor,
    this.gradientEndColor,
    this.gradientMidColor,
    this.backgroundGradientKind = 0,
    this.backgroundGradientColorCount = 2,
    this.catalogViewMode = 2,
    this.catalogFilter = 0,
    this.catalogSort = 0,
    this.orderPickerSort = 0,
    this.catalogCompactView = false,
    this.catalogDisplayMode = 0,
    this.historyAutoRefresh = true,
    this.strictMode = false,
    this.glassEffect = true,
    this.shadow3d = true,
    this.specularHighlights = true,
    this.tileShape = 0,
    this.iconPreset = 0,
    this.backgroundGradient = false,
    this.surfaceColor,
    this.buttonColor,
    this.textColor,
    this.textSecondaryColor,
    this.cardGradientEnabled = false,
    this.cardGradientStartColor,
    this.cardGradientEndColor,
    this.cardBorderColor,
    this.cardOpacity = 1.0,
    this.cardShadowIntensity = 0.0,
    this.snowEnabled = false,
    this.snowCount = 60,
    this.snowSize = 4.0,
    this.snowSpeed = 0.7,
    this.snowOpacity = 0.7,
  });

  AppSettings copyWith({
    RingtoneKind? ringtone,
    String? soundFile,
    bool clearSoundFile = false,
    int? themeIndex,
    int? themeMode,
    int? accentColor,
    bool clearAccentColor = false,
    int? iconStyle,
    bool? autoFillCompatibility,
    int? gradientDirection,
    int? gradientStartColor,
    int? gradientEndColor,
    int? gradientMidColor,
    bool clearGradientMidColor = false,
    int? backgroundGradientKind,
    int? backgroundGradientColorCount,
    bool clearGradientColors = false,
    int? catalogViewMode,
    int? catalogFilter,
    int? catalogSort,
    int? orderPickerSort,
    bool? catalogCompactView,
    int? catalogDisplayMode,
    bool? historyAutoRefresh,
    bool? strictMode,
    bool? glassEffect,
    bool? shadow3d,
    bool? specularHighlights,
    int? tileShape,
    int? iconPreset,
    bool? backgroundGradient,
    int? surfaceColor,
    int? buttonColor,
    int? textColor,
    int? textSecondaryColor,
    bool clearSurfaceColor = false,
    bool clearButtonColor = false,
    bool clearTextColor = false,
    bool clearTextSecondaryColor = false,
    bool? cardGradientEnabled,
    int? cardGradientStartColor,
    int? cardGradientEndColor,
    int? cardBorderColor,
    bool clearCardGradientStartColor = false,
    bool clearCardGradientEndColor = false,
    bool clearCardBorderColor = false,
    double? cardOpacity,
    double? cardShadowIntensity,
    bool? snowEnabled,
    double? snowCount,
    double? snowSize,
    double? snowSpeed,
    double? snowOpacity,
  }) => AppSettings(
    ringtone: ringtone ?? this.ringtone,
    soundFile: clearSoundFile ? null : (soundFile ?? this.soundFile),
    themeIndex: themeIndex ?? this.themeIndex,
    themeMode: themeMode ?? this.themeMode,
    accentColor: clearAccentColor ? null : (accentColor ?? this.accentColor),
    iconStyle: iconStyle ?? this.iconStyle,
    autoFillCompatibility: autoFillCompatibility ?? this.autoFillCompatibility,
    gradientDirection: gradientDirection ?? this.gradientDirection,
    gradientStartColor: clearGradientColors
        ? null
        : (gradientStartColor ?? this.gradientStartColor),
    gradientEndColor: clearGradientColors
        ? null
        : (gradientEndColor ?? this.gradientEndColor),
    gradientMidColor: clearGradientColors || clearGradientMidColor
        ? null
        : (gradientMidColor ?? this.gradientMidColor),
    backgroundGradientKind:
        backgroundGradientKind ?? this.backgroundGradientKind,
    backgroundGradientColorCount:
        backgroundGradientColorCount ?? this.backgroundGradientColorCount,
    catalogViewMode: catalogViewMode ?? this.catalogViewMode,
    catalogFilter: catalogFilter ?? this.catalogFilter,
    catalogSort: catalogSort ?? this.catalogSort,
    orderPickerSort: orderPickerSort ?? this.orderPickerSort,
    catalogCompactView: catalogCompactView ?? this.catalogCompactView,
    catalogDisplayMode: catalogDisplayMode ?? this.catalogDisplayMode,
    historyAutoRefresh: historyAutoRefresh ?? this.historyAutoRefresh,
    strictMode: strictMode ?? this.strictMode,
    glassEffect: glassEffect ?? this.glassEffect,
    shadow3d: shadow3d ?? this.shadow3d,
    specularHighlights: specularHighlights ?? this.specularHighlights,
    tileShape: tileShape ?? this.tileShape,
    iconPreset: iconPreset ?? this.iconPreset,
    backgroundGradient: backgroundGradient ?? this.backgroundGradient,
    surfaceColor: clearSurfaceColor ? null : (surfaceColor ?? this.surfaceColor),
    buttonColor: clearButtonColor ? null : (buttonColor ?? this.buttonColor),
    textColor: clearTextColor ? null : (textColor ?? this.textColor),
    textSecondaryColor: clearTextSecondaryColor
        ? null
        : (textSecondaryColor ?? this.textSecondaryColor),
    cardGradientEnabled: cardGradientEnabled ?? this.cardGradientEnabled,
    cardGradientStartColor: clearCardGradientStartColor
        ? null
        : (cardGradientStartColor ?? this.cardGradientStartColor),
    cardGradientEndColor: clearCardGradientEndColor
        ? null
        : (cardGradientEndColor ?? this.cardGradientEndColor),
    cardBorderColor: clearCardBorderColor
        ? null
        : (cardBorderColor ?? this.cardBorderColor),
    cardOpacity: cardOpacity ?? this.cardOpacity,
    cardShadowIntensity:
        cardShadowIntensity ?? this.cardShadowIntensity,
    snowEnabled: snowEnabled ?? this.snowEnabled,
    snowCount: snowCount ?? this.snowCount,
    snowSize: snowSize ?? this.snowSize,
    snowSpeed: snowSpeed ?? this.snowSpeed,
    snowOpacity: snowOpacity ?? this.snowOpacity,
  );

  /// Есть ли пользовательская настройка градиента.
  bool get hasCustomGradient =>
      gradientStartColor != null ||
      gradientEndColor != null ||
      gradientMidColor != null;

  /// Эффективные значения с учётом «Строгого режима».
  /// В строгом режиме выключены blur, тени, блики и объём иконок.
  bool get fxGlass => !strictMode && glassEffect;
  bool get fxShadow => !strictMode && shadow3d;
  bool get fxSpecular => !strictMode && specularHighlights;
  int get fxIconPreset => strictMode ? 4 : iconPreset;
  int get fxTileShape => tileShape;
}
