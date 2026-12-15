enum RingtoneKind { alarm, ringtone, notification, file }

extension RingtoneKindLabel on RingtoneKind {
  String get label => switch (this) {
    RingtoneKind.alarm => 'Системный будильник',
    RingtoneKind.ringtone => 'Системный рингтон',
    RingtoneKind.notification => 'Системное уведомление',
    RingtoneKind.file => 'Свой аудиофайл',
  };
}

/// Индекс выбранной цветовой схемы (0–4).
enum AppThemeIndex { emerald, graphite, daylight, amber, ocean }

extension AppThemeIndexLabel on AppThemeIndex {
  String get label => switch (this) {
    AppThemeIndex.emerald => 'Тёмно-изумрудная',
    AppThemeIndex.graphite => 'Графитовая синяя',
    AppThemeIndex.daylight => 'Светлая дневная',
    AppThemeIndex.amber => 'Индустриальная янтарная',
    AppThemeIndex.ocean => 'Ночной океан',
  };
}

/// Настройки оповещений и оформления. Хранятся в той же БД, поэтому попадают в бэкап.
class AppSettings {
  final RingtoneKind ringtone;

  /// Имя файла во внутренней папке sounds (только для RingtoneKind.file).
  final String? soundFile;

  /// Индекс выбранной цветовой темы.
  final int themeIndex;

  const AppSettings({
    this.ringtone = RingtoneKind.alarm,
    this.soundFile,
    this.themeIndex = 0,
  });

  AppSettings copyWith({
    RingtoneKind? ringtone,
    String? soundFile,
    bool clearSoundFile = false,
    int? themeIndex,
  }) => AppSettings(
    ringtone: ringtone ?? this.ringtone,
    soundFile: clearSoundFile ? null : (soundFile ?? this.soundFile),
    themeIndex: themeIndex ?? this.themeIndex,
  );
}
