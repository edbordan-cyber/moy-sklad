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

  const AppSettings({
    this.ringtone = RingtoneKind.alarm,
    this.soundFile,
    this.themeIndex = 0,
    this.accentColor,
    this.iconStyle = 0,
  });

  AppSettings copyWith({
    RingtoneKind? ringtone,
    String? soundFile,
    bool clearSoundFile = false,
    int? themeIndex,
    int? accentColor,
    bool clearAccentColor = false,
    int? iconStyle,
  }) => AppSettings(
    ringtone: ringtone ?? this.ringtone,
    soundFile: clearSoundFile ? null : (soundFile ?? this.soundFile),
    themeIndex: themeIndex ?? this.themeIndex,
    accentColor: clearAccentColor ? null : (accentColor ?? this.accentColor),
    iconStyle: iconStyle ?? this.iconStyle,
  );
}
