import 'package:flutter/material.dart';

import '../theme.dart';

/// Набор иконок папок каталога: ключ -> (подпись, контурная, залитая).
const List<(String, String, IconData, IconData)> kFolderIcons = [
  ('folder', 'Папка', Icons.folder_outlined, Icons.folder),
  ('car', 'Автомобиль', Icons.directions_car_outlined, Icons.directions_car),
  ('engine', 'Двигатель', Icons.engineering_outlined, Icons.engineering),
  ('turbo', 'Турбина', Icons.cyclone_outlined, Icons.cyclone),
  (
    'exhaust',
    'Выхлоп',
    Icons.precision_manufacturing_outlined,
    Icons.precision_manufacturing,
  ),
  ('wrench', 'Гаечный ключ', Icons.build_outlined, Icons.build),
  ('gear', 'Шестерёнка', Icons.settings_outlined, Icons.settings),
  ('bolt', 'Болт', Icons.bolt_outlined, Icons.bolt),
  ('wheel', 'Колесо', Icons.tire_repair, Icons.tire_repair),
  ('speed', 'Скорость', Icons.speed_outlined, Icons.speed),
  ('handyman', 'Инструмент', Icons.handyman_outlined, Icons.handyman),
];

IconData folderIconData(String key, {required bool filled}) {
  for (final (k, _, outline, solid) in kFolderIcons) {
    if (k == key) return filled ? solid : outline;
  }
  return filled ? Icons.folder : Icons.folder_outlined;
}

/// Палитра цветов папок (ARGB). null — цвет темы.
const List<int?> kFolderColors = [
  null,
  0xFF00BFA5,
  0xFF3B82F6,
  0xFF06B6D4,
  0xFF8B7CF6,
  0xFFF59E0B,
  0xFFF43F5E,
  0xFF22C55E,
  0xFF9DB4C8,
  0xFFEC4899,
  0xFFFF6B35,
  0xFF64748B,
];

Color _darken(Color c, double factor) {
  return Color.fromARGB(
    c.a.toInt(),
    (c.r * factor).round().clamp(0, 255),
    (c.g * factor).round().clamp(0, 255),
    (c.b * factor).round().clamp(0, 255),
  );
}

/// Иконка папки в стеклянной «плитке» с градиентом.
/// [iconStyle]: 0 — контурная, 1 — залитая, 2 — градиентная (двухцветная).
class FolderIcon extends StatelessWidget {
  final String iconKey;
  final int? colorValue;
  final int iconStyle;
  final double size;

  const FolderIcon({
    super.key,
    required this.iconKey,
    this.colorValue,
    required this.iconStyle,
    this.size = 48,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = iconStyle.clamp(0, 2);
    final filled = style != 0;
    final icon = folderIconData(iconKey, filled: filled);

    final Color base = colorValue != null ? Color(colorValue!) : scheme.primary;
    final gradientColors = style == 2
        ? [_darken(base, 0.55), base]
        : style == 1
        ? [base, base]
        : [base.withValues(alpha: 0.18), base.withValues(alpha: 0.10)];

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.32),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradientColors,
        ),
        border: Border.all(color: scheme.outline.withValues(alpha: 0.25)),
      ),
      child: Icon(
        icon,
        size: size * 0.52,
        color: style == 0 ? base : Colors.white,
      ),
    );
  }
}

/// Градиентный фон плитки папки (для фона всей карточки папки).
LinearGradient folderGradient(
  AppThemeKind kind,
  int? colorValue, {
  int direction = 2,
  int? startColor,
  int? endColor,
}) {
  final (begin, finish) = AppTheme.gradientAlignment(direction);
  if (colorValue != null) {
    final c = Color(colorValue);
    return LinearGradient(
      begin: begin,
      end: finish,
      colors: [_darken(c, 0.45), _darken(c, 0.8)],
    );
  }
  return AppTheme.gradient(
    kind,
    direction: direction,
    startColor: startColor,
    endColor: endColor,
  );
}
