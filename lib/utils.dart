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
