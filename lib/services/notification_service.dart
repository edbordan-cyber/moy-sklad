import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/calendar_event.dart';

/// Точные локальные уведомления для записей календаря.
/// Работают через AlarmManager даже при закрытом приложении.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const String _channelId = 'calendar_events';
  static const String _channelName = 'Напоминания календаря';
  static const String _channelDescription =
      'Напоминания о записях в календаре в выбранное время';

  tz.Location? _location;
  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      _location = tz.getLocation(info.identifier);
    } catch (_) {
      // Если устройство вернуло неизвестную зону — используем московское время.
      try {
        _location = tz.getLocation('Europe/Moscow');
      } catch (_) {
        _location = tz.UTC;
      }
    }
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _plugin.initialize(settings: settings);
    _initialized = true;
  }

  /// Запрашивает разрешения на уведомления и точные будильники (Android 12+/13+).
  Future<void> requestPermissions() async {
    await init();
    if (defaultTargetPlatform != TargetPlatform.android) return;
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
    await android?.requestExactAlarmsPermission();
  }

  /// Отменяет ранее запланированное уведомление записи.
  Future<void> cancelEvent(int? notificationId) async {
    if (notificationId == null) return;
    await init();
    await _plugin.cancel(id: notificationId);
  }

  /// Планирует (или перепланирует) уведомление для записи.
  /// При отключённом напоминании / отмеченной задаче / прошедшем времени
  /// ранее запланированное уведомление отменяется.
  Future<void> scheduleEvent(CalendarEvent event) async {
    await init();
    final id = event.notificationId ?? 1;
    await _plugin.cancel(id: id);
    if (!event.remindEnabled || event.done) return;
    final fireAt = event.notifyAt;
    if (!fireAt.isAfter(DateTime.now())) return;

    await requestPermissions();
    final location = _location!;
    final scheduledDate = tz.TZDateTime(
      location,
      fireAt.year,
      fireAt.month,
      fireAt.day,
      fireAt.hour,
      fireAt.minute,
    );

    const androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.max,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
      visibility: NotificationVisibility.public,
      ticker: 'Напоминание календаря',
    );
    const details = NotificationDetails(android: androidDetails);

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final canExact = await android?.canScheduleExactNotifications() ?? false;
    final mode = canExact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

    await _plugin.zonedSchedule(
      id: id,
      title: 'Календарь · ${DateFormat('HH:mm').format(event.scheduledAt)}',
      body: event.text,
      scheduledDate: scheduledDate,
      notificationDetails: details,
      androidScheduleMode: mode,
      payload: event.id,
    );
  }

  /// Восстанавливает все активные напоминания после запуска приложения
  /// (в том числе после перезагрузки устройства).
  Future<void> rescheduleAll(List<CalendarEvent> events) async {
    await init();
    if (defaultTargetPlatform == TargetPlatform.android) {
      await requestPermissions();
      await _plugin.cancelAll();
    }
    for (final event in events) {
      if (event.remindEnabled && !event.done) {
        await scheduleEvent(event);
      }
    }
  }
}
