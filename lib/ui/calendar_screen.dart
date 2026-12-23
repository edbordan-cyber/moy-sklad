import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../data/app_store.dart';
import '../models/calendar_event.dart';
import '../services/notification_service.dart';
import '../utils.dart';
import 'widgets.dart';

/// Тёмно-изумрудная палитра календаря (в стиле экрана «Подбор изделия»).
class _Colors {
  static const bgStart = Color(0xFF061412);
  static const bgEnd = Color(0xFF0B221E);
  static const cardBg = Color(0xFF112824);
  static const cardBorder = Color(0xFF1E423C);
  static const accent = Color(0xFF1DE9B6);
  static const textPrimary = Color(0xFFFFFFFF);
  static const textSecondary = Color(0xFFB0D9CE);
  static const textMuted = Color(0xFF6A8A82);
  static const weekend = Color(0xFFFF6B6B);
  static const warning = Color(0xFFF59E0B);
  static const error = Color(0xFFEF4444);
}

const _months = [
  'Январь',
  'Февраль',
  'Март',
  'Апрель',
  'Май',
  'Июнь',
  'Июль',
  'Август',
  'Сентябрь',
  'Октябрь',
  'Ноябрь',
  'Декабрь',
];

const _weekdays = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
const _weekdaysFull = [
  'понедельник',
  'вторник',
  'среда',
  'четверг',
  'пятница',
  'суббота',
  'воскресенье',
];

const _remindOptions = <(int, String)>[
  (0, 'В момент события'),
  (15, 'За 15 минут'),
  (30, 'За 30 минут'),
  (60, 'За 1 час'),
  (120, 'За 2 часа'),
  (1440, 'За 1 день'),
];

/// Пятая вкладка: календарь с заметками, голосовым вводом
/// и точными локальными напоминаниями.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late DateTime _month;
  late DateTime _selectedDay;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
    _selectedDay = DateTime(now.year, now.month, now.day);
    // Разрешения на уведомления запрашиваются мягко при открытии вкладки.
    NotificationService.instance.requestPermissions();
  }

  void _changeMonth(int delta) {
    setState(() => _month = DateTime(_month.year, _month.month + delta));
  }

  void _goToday() {
    final now = DateTime.now();
    setState(() {
      _month = DateTime(now.year, now.month);
      _selectedDay = DateTime(now.year, now.month, now.day);
    });
  }

  List<CalendarEvent> _eventsForDay(DateTime day, AppStore store) {
    final key = _dateKey(day);
    final events = store.calendarEvents
        .where((e) => e.dateKey == key)
        .toList()
      ..sort((a, b) => a.timeKey.compareTo(b.timeKey));
    return events;
  }

  Set<String> _daysWithEvents(AppStore store) =>
      store.calendarEvents.map((e) => e.dateKey).toSet();

  Future<void> _openEditor(
    AppStore store, {
    CalendarEvent? event,
    DateTime? initialDate,
  }) async {
    final saved = await showModalBottomSheet<CalendarEvent>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _Colors.cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _EventEditorSheet(
        event: event,
        initialDate: initialDate ?? _selectedDay,
      ),
    );
    if (saved == null || !mounted) return;
    await store.saveCalendarEvent(saved);
    setState(() {
      _month = DateTime(saved.date.year, saved.date.month);
      _selectedDay = DateTime(saved.date.year, saved.date.month, saved.date.day);
    });
  }

  Future<void> _confirmDelete(AppStore store, CalendarEvent event) async {
    final ok = await confirmAction(
      context,
      title: 'Удалить запись?',
      message: '«${event.text}» и её напоминание будут удалены.',
    );
    if (!ok || !mounted) return;
    await store.deleteCalendarEvent(event);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppStore>(
      builder: (context, store, _) {
        final eventsByDay = _daysWithEvents(store);
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [_Colors.bgStart, _Colors.bgEnd],
            ),
          ),
          child: SafeArea(
            top: true,
            bottom: false,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 12, 4),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Календарь',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: _Colors.textPrimary,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _goToday,
                          icon: const Icon(Icons.today_outlined, size: 18),
                          label: const Text('Сегодня'),
                          style: TextButton.styleFrom(
                            foregroundColor: _Colors.accent,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: _Colors.accent.withValues(alpha: 0.4),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Навигация по месяцам
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Предыдущий месяц',
                          icon: const Icon(Icons.chevron_left, size: 26),
                          color: _Colors.textSecondary,
                          onPressed: () => _changeMonth(-1),
                        ),
                        Expanded(
                          child: Text(
                            '${_months[_month.month - 1]} ${_month.year}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: _Colors.textPrimary,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Следующий месяц',
                          icon: const Icon(Icons.chevron_right, size: 26),
                          color: _Colors.textSecondary,
                          onPressed: () => _changeMonth(1),
                        ),
                      ],
                    ),
                  ),
                  // Дни недели
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        for (var i = 0; i < 7; i++)
                          Expanded(
                            child: Center(
                              child: Text(
                                _weekdays[i],
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: i >= 5
                                      ? _Colors.weekend
                                      : _Colors.textMuted,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  _buildMonthGrid(store, eventsByDay, today),
                  _buildSelectedDaySection(store, today),
                  const SizedBox(height: 96),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMonthGrid(
    AppStore store,
    Set<String> eventsByDay,
    DateTime today,
  ) {
    final firstDay = DateTime(_month.year, _month.month, 1);
    final offset = firstDay.weekday - 1; // Пн = 0
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final totalCells = ((offset + daysInMonth + 6) ~/ 7) * 7;
    final cells = <Widget>[];
    for (var i = 0; i < totalCells; i++) {
      final day = DateTime(_month.year, _month.month, 1 - offset + i);
      final inMonth = day.month == _month.month;
      final isSelected = _sameDay(day, _selectedDay);
      final isToday = _sameDay(day, today);
      final hasEvents = eventsByDay.contains(_dateKey(day));
      cells.add(_buildDayCell(store, day, inMonth, isSelected, isToday, hasEvents));
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Column(
        children: [
          for (var row = 0; row < totalCells ~/ 7; row++)
            Row(
              children: cells.sublist(row * 7, row * 7 + 7),
            ),
        ],
      ),
    );
  }

  Widget _buildDayCell(
    AppStore store,
    DateTime day,
    bool inMonth,
    bool isSelected,
    bool isToday,
    bool hasEvents,
  ) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          setState(() {
            if (!inMonth) _month = DateTime(day.year, day.month);
            _selectedDay = DateTime(day.year, day.month, day.day);
          });
        },
        onLongPress: () {
          final picked = DateTime(day.year, day.month, day.day);
          setState(() {
            if (!inMonth) _month = DateTime(day.year, day.month);
            _selectedDay = picked;
          });
          _openEditor(store, initialDate: picked);
        },
        child: Container(
          height: 54,
          margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          decoration: BoxDecoration(
            color: isSelected ? _Colors.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: isToday && !isSelected
                ? Border.all(color: _Colors.accent.withValues(alpha: 0.65))
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${day.day}',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight:
                      isSelected || isToday ? FontWeight.w800 : FontWeight.w500,
                  color: isSelected
                      ? _Colors.bgStart
                      : (!inMonth
                          ? _Colors.textMuted
                          : (day.weekday >= 6
                              ? _Colors.weekend
                              : _Colors.textPrimary)),
                ),
              ),
              const SizedBox(height: 3),
              if (hasEvents)
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isSelected ? _Colors.bgStart : _Colors.accent,
                  ),
                )
              else
                const SizedBox(height: 5),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSelectedDaySection(AppStore store, DateTime today) {
    final events = _eventsForDay(_selectedDay, store);
    final weekday = _weekdaysFull[_selectedDay.weekday - 1];
    final countText = events.isEmpty
        ? 'нет событий'
        : '${events.length} ${_pluralEvents(events.length)}';
    final dateLabel = _sameDay(_selectedDay, today)
        ? 'Сегодня, ${_dayTitle(_selectedDay)}'
        : _dayTitle(_selectedDay);

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _Colors.cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _Colors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dateLabel,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: _Colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$weekday • $countText',
                      style: const TextStyle(
                        fontSize: 13,
                        color: _Colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: () => _openEditor(store),
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: _Colors.accent,
                  ),
                  child: const Icon(
                    Icons.add,
                    size: 26,
                    color: _Colors.bgStart,
                  ),
                ),
              ),
            ],
          ),
          if (events.isEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(0, 14, 0, 4),
              child: Text(
                'Нажмите «+» или удерживайте день в календаре, чтобы добавить заметку.',
                style: TextStyle(fontSize: 13, color: _Colors.textMuted),
              ),
            )
          else ...[
            const SizedBox(height: 14),
            for (final event in events) _buildEventCard(store, event),
          ],
        ],
      ),
    );
  }

  Widget _buildEventCard(AppStore store, CalendarEvent event) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: _Colors.bgStart.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _Colors.cardBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                event.timeKey,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _Colors.accent,
                ),
              ),
              if (event.remindEnabled) ...[
                const SizedBox(height: 3),
                const Icon(
                  Icons.notifications_active_outlined,
                  size: 14,
                  color: _Colors.warning,
                ),
              ],
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              event.text,
              style: TextStyle(
                fontSize: 14,
                color: event.done ? _Colors.textMuted : _Colors.textPrimary,
                decoration:
                    event.done ? TextDecoration.lineThrough : TextDecoration.none,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: event.done ? 'Отметить невыполненным' : 'Выполнено',
            icon: Icon(
              event.done ? Icons.check_circle : Icons.radio_button_unchecked,
              color: event.done ? _Colors.accent : _Colors.textMuted,
              size: 22,
            ),
            onPressed: () =>
                store.saveCalendarEvent(event.copyWith(done: !event.done)),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Редактировать',
            icon: const Icon(Icons.edit_outlined, size: 19),
            color: _Colors.textSecondary,
            onPressed: () => _openEditor(store, event: event),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Удалить',
            icon: const Icon(Icons.delete_outline, size: 19),
            color: _Colors.error,
            onPressed: () => _confirmDelete(store, event),
          ),
        ],
      ),
    );
  }
}

/// Форма создания/редактирования записи календаря.
class _EventEditorSheet extends StatefulWidget {
  final CalendarEvent? event;
  final DateTime initialDate;

  const _EventEditorSheet({
    required this.initialDate,
    this.event,
  });

  @override
  State<_EventEditorSheet> createState() => _EventEditorSheetState();
}

class _EventEditorSheetState extends State<_EventEditorSheet> {
  late DateTime _date;
  late TimeOfDay _time;
  late final TextEditingController _text;
  late bool _remindEnabled;
  late int _remindOffset;

  final _speech = SpeechToText();
  bool _speechReady = false;
  bool _isListening = false;

  @override
  void initState() {
    super.initState();
    final event = widget.event;
    _date = event?.date ??
        DateTime(
          widget.initialDate.year,
          widget.initialDate.month,
          widget.initialDate.day,
        );
    _time = event == null
        ? TimeOfDay.now()
        : TimeOfDay(hour: event.time.hour, minute: event.time.minute);
    _text = TextEditingController(text: event?.text ?? '');
    _remindEnabled = event?.remindEnabled ?? true;
    _remindOffset = event?.remindOffsetMinutes ?? 0;
    _initSpeech();
  }

  @override
  void dispose() {
    _speech.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _initSpeech() async {
    try {
      _speechReady = await _speech.initialize(
        onStatus: (status) {
          if (!mounted) return;
          if (status == 'done' || status == 'notListening') {
            setState(() => _isListening = false);
          }
        },
        onError: (error) {
          if (!mounted) return;
          setState(() => _isListening = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Ошибка распознавания: ${error.errorMsg}')),
          );
        },
      );
    } catch (_) {
      _speechReady = false;
    }
  }

  Future<void> _toggleListening() async {
    if (_isListening) {
      await _speech.stop();
      if (mounted) setState(() => _isListening = false);
      return;
    }

    final mic = await Permission.microphone.request();
    if (!mic.isGranted) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Разрешите доступ к микрофону для голосового ввода'),
        ),
      );
      return;
    }
    if (!_speechReady) {
      await _initSpeech();
    }
    if (!_speechReady) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Голосовой ввод недоступен на этом устройстве')),
      );
      return;
    }

    await _speech.listen(
      onResult: (result) {
        if (!mounted) return;
        final words = result.recognizedWords;
        if (words.isNotEmpty) {
          setState(() {
            _text.text = words;
            _text.selection = TextSelection.collapsed(offset: words.length);
          });
        }
      },
      listenOptions: SpeechListenOptions(
        localeId: 'ru_RU',
        partialResults: true,
        cancelOnError: true,
      ),
    );
    if (mounted) setState(() => _isListening = _speech.isListening);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      locale: const Locale('ru'),
    );
    if (picked != null && mounted) {
      setState(() => _date = DateTime(picked.year, picked.month, picked.day));
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
    );
    if (picked != null && mounted) setState(() => _time = picked);
  }

  Future<void> _save() async {
    final text = _text.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Введите текст заметки')),
      );
      return;
    }
    if (_isListening) await _speech.stop();
    if (_remindEnabled) {
      await NotificationService.instance.requestPermissions();
    }
    final now = DateTime.now();
    final event = CalendarEvent(
      id: widget.event?.id ?? newId(),
      date: _date,
      time: DateTime(2000, 1, 1, _time.hour, _time.minute),
      text: text,
      remindEnabled: _remindEnabled,
      remindOffsetMinutes: _remindEnabled ? _remindOffset : 0,
      notificationId: widget.event?.notificationId,
      done: widget.event?.done ?? false,
      createdAt: widget.event?.createdAt ?? now.millisecondsSinceEpoch,
    );
    if (mounted) Navigator.pop(context, event);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.event == null ? 'Новая запись' : 'Редактировать запись',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: _Colors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    color: _Colors.textSecondary,
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _PickerTile(
                      icon: Icons.calendar_today_outlined,
                      label: _dayTitle(_date),
                      onTap: _pickDate,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _PickerTile(
                      icon: Icons.access_time_rounded,
                      label:
                          '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}',
                      onTap: _pickTime,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _text,
                      maxLines: 4,
                      minLines: 3,
                      style: const TextStyle(color: _Colors.textPrimary),
                      decoration: InputDecoration(
                        hintText: 'Текст заметки…',
                        hintStyle: const TextStyle(color: _Colors.textMuted),
                        filled: true,
                        fillColor: _Colors.bgStart,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: _Colors.cardBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: _Colors.cardBorder),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: _toggleListening,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _isListening
                            ? _Colors.error
                            : _Colors.accent.withValues(alpha: 0.16),
                        border: Border.all(
                          color: _isListening ? _Colors.error : _Colors.accent,
                          width: 2,
                        ),
                      ),
                      child: Icon(
                        _isListening ? Icons.mic : Icons.mic_none_rounded,
                        size: 28,
                        color: _isListening
                            ? _Colors.textPrimary
                            : _Colors.accent,
                      ),
                    ),
                  ),
                ],
              ),
              if (_isListening)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _Colors.error,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Слушаю… говорите по-русски',
                        style: TextStyle(
                          fontSize: 13,
                          color: _Colors.warning,
                        ),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: _toggleListening,
                        child: const Text('Остановить'),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Напомнить',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _Colors.textPrimary,
                  ),
                ),
                subtitle: const Text(
                  'Точное уведомление даже при закрытом приложении',
                  style: TextStyle(fontSize: 12, color: _Colors.textMuted),
                ),
                value: _remindEnabled,
                activeColor: _Colors.accent,
                onChanged: (v) => setState(() => _remindEnabled = v),
              ),
              if (_remindEnabled) ...[
                const SizedBox(height: 8),
                const Text(
                  'Когда напомнить',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _Colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (minutes, label) in _remindOptions)
                      ChoiceChip(
                        label: Text(label),
                        selected: _remindOffset == minutes,
                        onSelected: (_) =>
                            setState(() => _remindOffset = minutes),
                        selectedColor: _Colors.accent,
                        labelStyle: TextStyle(
                          color: _remindOffset == minutes
                              ? _Colors.bgStart
                              : _Colors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                        backgroundColor: _Colors.bgStart,
                        side: const BorderSide(color: _Colors.cardBorder),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  if (widget.event != null)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close, size: 18),
                        label: const Text('Отмена'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _Colors.textSecondary,
                          side: const BorderSide(color: _Colors.cardBorder),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                  if (widget.event != null) const SizedBox(width: 10),
                  Expanded(
                    flex: widget.event != null ? 2 : 1,
                    child: FilledButton.icon(
                      onPressed: _save,
                      icon: const Icon(Icons.check, size: 20),
                      label: const Text('Сохранить'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _Colors.accent,
                        foregroundColor: _Colors.bgStart,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        textStyle: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PickerTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _PickerTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: _Colors.bgStart,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _Colors.cardBorder),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: _Colors.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: _Colors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _dateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String _dayTitle(DateTime d) =>
    '${d.day} ${_months[d.month - 1].toLowerCase()} ${d.year}';

String _pluralEvents(int n) {
  final mod10 = n % 10;
  final mod100 = n % 100;
  if (mod10 == 1 && mod100 != 11) return 'событие';
  if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
    return 'события';
  }
  return 'событий';
}
