enum RingtoneKind { alarm, ringtone, notification, file }

extension RingtoneKindLabel on RingtoneKind {
  String get label => switch (this) {
    RingtoneKind.alarm => 'Системный будильник',
    RingtoneKind.ringtone => 'Системный рингтон',
    RingtoneKind.notification => 'Системное уведомление',
    RingtoneKind.file => 'Свой аудиофайл',
  };
}

/// Настройки оповещений и оформления. Хранятся в той же БД, поэтому попадают в бэкап.
class AppSettings {
  final RingtoneKind ringtone;

  /// Имя файла во внутренней папке sounds (только для RingtoneKind.file).
  final String? soundFile;

  /// Индекс выбранной цветовой темы (0–7, см. AppThemeKind в theme.dart).
  final int themeIndex;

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

  /// Отображение каталога: 0 — плитка (карточки), 1 — список (компактные строки).
  final int catalogViewMode;

  /// История: мгновенное обновление списка (true) или ручной режим (false).
  final bool historyAutoRefresh;

  const AppSettings({
    this.ringtone = RingtoneKind.alarm,
    this.soundFile,
    this.themeIndex = 0,
    this.accentColor,
    this.iconStyle = 0,
    this.autoFillCompatibility = true,
    this.gradientDirection = 2,
    this.gradientStartColor,
    this.gradientEndColor,
    this.catalogViewMode = 0,
    this.historyAutoRefresh = true,
  });

  AppSettings copyWith({
    RingtoneKind? ringtone,
    String? soundFile,
    bool clearSoundFile = false,
    int? themeIndex,
    int? accentColor,
    bool clearAccentColor = false,
    int? iconStyle,
    bool? autoFillCompatibility,
    int? gradientDirection,
    int? gradientStartColor,
    int? gradientEndColor,
    bool clearGradientColors = false,
    int? catalogViewMode,
    bool? historyAutoRefresh,
  }) => AppSettings(
    ringtone: ringtone ?? this.ringtone,
    soundFile: clearSoundFile ? null : (soundFile ?? this.soundFile),
    themeIndex: themeIndex ?? this.themeIndex,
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
    catalogViewMode: catalogViewMode ?? this.catalogViewMode,
    historyAutoRefresh: historyAutoRefresh ?? this.historyAutoRefresh,
  );

  /// Есть ли пользовательская настройка градиента.
  bool get hasCustomGradient =>
      gradientStartColor != null || gradientEndColor != null;
}
