import 'dart:math';

import 'package:intl/intl.dart';

/// Генератор идентификаторов без дополнительных зависимостей.
String newId() {
  final suffix = Random().nextInt(1 << 30).toRadixString(36);
  return '${DateTime.now().microsecondsSinceEpoch}_$suffix';
}

/// Число без лишних нулей: 5.5, 6, 0.25.
String fmt(num value) {
  final v = value.toDouble();
  String s = v.toStringAsFixed(2);
  if (s.endsWith('.00')) {
    s = s.substring(0, s.length - 3);
  } else if (s.endsWith('0')) {
    s = s.substring(0, s.length - 1);
  }
  if (s == '-0') s = '0';
  return s;
}

String money(num value) => '${fmt(value)} ₽';

String dateStr(DateTime d) => DateFormat('dd.MM.yyyy').format(d);

String dateTimeStr(DateTime d) => DateFormat('dd.MM.yyyy HH:mm').format(d);

/// Дата и точное время с секундами — для карточек истории.
String dateTimeFullStr(DateTime d) =>
    DateFormat('dd.MM.yyyy HH:mm:ss').format(d);

String fileStamp([DateTime? d]) {
  final now = d ?? DateTime.now();
  return '${_two(now.day)}_${_two(now.month)}_${now.year}_${_two(now.hour)}_${_two(now.minute)}';
}

String _two(int n) => n.toString().padLeft(2, '0');

/// Безопасный разбор числа из текстового поля (поддерживает запятую).
double? parseDouble(String text) {
  final cleaned = text.trim().replaceAll(',', '.').replaceAll(' ', '');
  if (cleaned.isEmpty) return null;
  return double.tryParse(cleaned);
}

String safeFileName(String name) {
  final replaced = name
      .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
      .replaceAll(' ', '_');
  return replaced.isEmpty ? 'file' : replaced;
}

/// Теги совместимости хранятся одной строкой через запятую.
List<String> parseTags(String value) => value
    .split(',')
    .map((tag) => tag.trim())
    .where((tag) => tag.isNotEmpty)
    .toList(growable: false);

/// Объединение тегов без дублей и лишних пробелов.
List<String> mergeTags(Iterable<String> groups) {
  final result = <String>[];
  final seen = <String>{};
  for (final group in groups) {
    for (final tag in parseTags(group)) {
      if (seen.add(tag.toLowerCase())) result.add(tag);
    }
  }
  return result;
}

/// Разбор HEX-цвета (#RRGGBB или RRGGBB). Возвращает ARGB или null.
int? parseHexColor(String text) {
  var value = text.trim().replaceAll('#', '');
  if (value.length == 6) value = 'FF$value';
  if (value.length != 8) return null;
  return int.tryParse(value, radix: 16);
}

/// HEX-представление ARGB-цвета без альфы (#RRGGBB).
String hexColor(int argb) =>
    '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
