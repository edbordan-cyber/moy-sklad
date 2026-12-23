/// Запись календаря с напоминанием.
/// Дата хранится как 'yyyy-MM-dd', время как 'HH:mm' — без привязки к UTC,
/// чтобы напоминание срабатывало в местном времени устройства.
class CalendarEvent {
  final String id;
  final DateTime date;
  final DateTime time;
  final String text;
  final bool remindEnabled;
  final int remindOffsetMinutes; // 0, 15, 30, 60, 120, 1440
  final int? notificationId;
  final bool done;
  final int createdAt;

  CalendarEvent({
    required this.id,
    required this.date,
    required this.time,
    required this.text,
    this.remindEnabled = true,
    this.remindOffsetMinutes = 0,
    int? notificationId,
    this.done = false,
    required this.createdAt,
  }) : notificationId = notificationId ?? _makeNotificationId(id);

  /// Момент события в местном времени (дата + время).
  DateTime get scheduledAt => DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );

  /// Момент срабатывания напоминания с учётом выбранного интервала.
  DateTime get notifyAt =>
      scheduledAt.subtract(Duration(minutes: remindOffsetMinutes));

  String get dateKey =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  String get timeKey =>
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';

  CalendarEvent copyWith({
    DateTime? date,
    DateTime? time,
    String? text,
    bool? remindEnabled,
    int? remindOffsetMinutes,
    int? notificationId,
    bool? done,
  }) =>
      CalendarEvent(
        id: id,
        date: date ?? this.date,
        time: time ?? this.time,
        text: text ?? this.text,
        remindEnabled: remindEnabled ?? this.remindEnabled,
        remindOffsetMinutes: remindOffsetMinutes ?? this.remindOffsetMinutes,
        notificationId: notificationId ?? this.notificationId,
        done: done ?? this.done,
        createdAt: createdAt,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'date': dateKey,
        'time': timeKey,
        'text': text,
        'remind_enabled': remindEnabled ? 1 : 0,
        'remind_offset_minutes': remindOffsetMinutes,
        'notification_id': notificationId,
        'done': done ? 1 : 0,
        'created_at': createdAt,
      };

  factory CalendarEvent.fromMap(Map<String, dynamic> map) {
    final partsDate = (map['date'] as String).split('-').map(int.parse).toList();
    final partsTime = (map['time'] as String).split(':').map(int.parse).toList();
    return CalendarEvent(
      id: map['id'] as String,
      date: DateTime(partsDate[0], partsDate[1], partsDate[2]),
      time: DateTime(2000, 1, 1, partsTime[0], partsTime[1]),
      text: map['text'] as String,
      remindEnabled: (map['remind_enabled'] as int? ?? 1) != 0,
      remindOffsetMinutes: map['remind_offset_minutes'] as int? ?? 0,
      notificationId: map['notification_id'] as int?,
      done: (map['done'] as int? ?? 0) != 0,
      createdAt: map['created_at'] as int? ?? 0,
    );
  }

  static int _makeNotificationId(String id) {
    final hash = id.hashCode & 0x7fffffff;
    return hash == 0 ? 1 : hash;
  }
}
