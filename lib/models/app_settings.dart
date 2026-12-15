enum RingtoneKind { alarm, ringtone, notification, file }

extension RingtoneKindLabel on RingtoneKind {
  String get label => switch (this) {
        RingtoneKind.alarm => 'Системный будильник',
        RingtoneKind.ringtone => 'Системный рингтон',
        RingtoneKind.notification => 'Системное уведомление',
        RingtoneKind.file => 'Свой аудиофайл',
      };
}

/// Настройки оповещений. Хранятся в той же БД, поэтому попадают в бэкап.
class AppSettings {
  final RingtoneKind ringtone;
  /// Имя файла во внутренней папке sounds (только для RingtoneKind.file).
  final String? soundFile;

  const AppSettings({
    this.ringtone = RingtoneKind.alarm,
    this.soundFile,
  });

  AppSettings copyWith({RingtoneKind? ringtone, String? soundFile, bool clearSoundFile = false}) =>
      AppSettings(
        ringtone: ringtone ?? this.ringtone,
        soundFile: clearSoundFile ? null : (soundFile ?? this.soundFile),
      );
}
