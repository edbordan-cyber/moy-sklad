import 'dart:math';

import 'package:flutter/material.dart';

import '../models/app_settings.dart';
import '../theme.dart';
import 'glass.dart';

/// Набор иконок папок каталога: ключ -> (подпись, контурная иконка).
/// Все иконки — строгие инженерные силуэты автомобильной тематики:
/// точная толщина линии, выровненные пропорции, без «игрушечной» геометрии.
const List<(String, String, IconData)> kFolderIcons = [
  ('folder', 'Папка', Icons.folder_outlined),
  ('car', 'Автомобиль', Icons.directions_car_outlined),
  ('engine', 'Двигатель', Icons.engineering_outlined),
  ('turbo', 'Турбина', Icons.cyclone_outlined),
  ('exhaust', 'Выхлоп (даунпайп)', Icons.precision_manufacturing_outlined),
  ('wrench', 'Гаечный ключ', Icons.build_outlined),
  ('gear', 'Шестерёнка', Icons.settings_outlined),
  ('bolt', 'Болт', Icons.bolt_outlined),
  ('wheel', 'Колесо (диск)', Icons.tire_repair_outlined),
  ('speed', 'Скорость', Icons.speed_outlined),
  ('handyman', 'Инструмент', Icons.handyman_outlined),
];

/// Встроенные обложки марок из `assets/images/brands/` (16 PNG, нарезаны
/// из коллажа 4x4). Значение пишется в `ProductCategory.photo` как
/// `brands/N_*.png`: StoredImage находит его через asset-fallback
/// `assets/images/brands/N_*.png`, отдельной колонки в БД не требуется.
/// Пара (значение photo, подпись).
const List<(String, String)> kBuiltinBrandIcons = [
  ('brands/1_vw.png', 'VW'),
  ('brands/2_audi.png', 'Audi'),
  ('brands/3_skoda.png', 'Skoda'),
  ('brands/4_seat.png', 'Seat'),
  ('brands/5_porsche.png', 'Porsche'),
  ('brands/6_bmw.png', 'BMW'),
  ('brands/7_mini.png', 'MINI'),
  ('brands/8_mercedes.png', 'Mercedes'),
  ('brands/9_renault.png', 'Renault'),
  ('brands/10_peugeot.png', 'Peugeot'),
  ('brands/11_hyundai.png', 'Hyundai'),
  ('brands/12_kia.png', 'Kia'),
  ('brands/13_tank.png', 'Tank'),
  ('brands/14_geely.png', 'Geely'),
  ('brands/15_lexus.png', 'Lexus'),
  ('brands/16_dodge.png', 'Dodge'),
];

IconData folderIconData(String key) {
  for (final (k, _, icon) in kFolderIcons) {
    if (k == key) return icon;
  }
  return Icons.folder_outlined;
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

String folderColorName(int? value) {
  if (value == null) return 'Цвет темы';
  final colors = {
    0xFF00BFA5: 'Изумруд',
    0xFF3B82F6: 'Синий',
    0xFF06B6D4: 'Бирюза',
    0xFF8B7CF6: 'Фиолет',
    0xFFF59E0B: 'Янтарь',
    0xFFF43F5E: 'Красный',
    0xFF22C55E: 'Зелёный',
    0xFF9DB4C8: 'Титан',
    0xFFEC4899: 'Фуксия',
    0xFFFF6B35: 'Оранжевый',
    0xFF64748B: 'Графит',
  };
  return colors[value] ?? 'Цвет';
}

TileShape tileShapeFromIndex(int index) => switch (index.clamp(0, 2)) {
  0 => TileShape.squircle,
  1 => TileShape.circle,
  _ => TileShape.hexagon,
};

/// Плитка иконки папки в выбранном пресете и форме.
/// Используется во всех разделах (каталог, склад, шторки редактирования).
class FolderIcon extends StatelessWidget {
  final String iconKey;
  final int? colorValue;
  final AppSettings settings;
  final double size;

  const FolderIcon({
    super.key,
    required this.iconKey,
    this.colorValue,
    required this.settings,
    this.size = 48,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tint = colorValue != null ? Color(colorValue!) : scheme.primary;
    final preset = settings.fxIconPreset;
    final shape = tileShapeBorder(
      tileShapeFromIndex(settings.fxTileShape),
      size * 0.34,
    );
    final shadowColor = settings.fxShadow ? Colors.black : Colors.transparent;

    final base = Container(
      width: size,
      height: size,
      decoration: ShapeDecoration(
        shape: shape,
        color: tint.withValues(alpha: 0.14),
        shadows: preset == 3 && settings.fxShadow
            ? [
                BoxShadow(
                  color: shadowColor.withValues(alpha: 0.35),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
                BoxShadow(
                  color: shadowColor.withValues(alpha: 0.2),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ]
            : preset == 4 && settings.fxShadow
            ? const []
            : const [],
      ),
      child: Center(
        child: Icon(
          folderIconData(iconKey),
          size: size * 0.46,
          color: _iconColor(scheme, tint, preset),
        ),
      ),
    );

    // Пресеты профессионального стиля иконок.
    if (preset == 0) {
      // Optical Glass: стеклянный объём, блик по верхнему краю, контур.
      return GlassPanel(
        child: base,
        blurEnabled: settings.fxGlass,
        radius: size * 0.34,
        bevelAlpha: 0.5,
        bevel3d: settings.fxShadow && settings.fxSpecular,
        tint: tint,
        shadows: settings.fxShadow
            ? Glass.depth(enabled: true, shadow: shadowColor)
            : [],
      );
    }
    if (preset == 1) {
      // Anodized Aluminum: строгий металл, фаска, гравированный символ.
      return _metalTile(context, size, shape, tint, shadowColor);
    }
    if (preset == 2) {
      // Dark Titanium / Carbon: глубокий графит, контрастный символ.
      return Container(
        width: size,
        height: size,
        decoration: ShapeDecoration(
          shape: shape,
          color: const Color(0xFF12181E),
          shadows: settings.fxShadow
              ? Glass.depth(enabled: true, shadow: shadowColor)
              : [],
        ),
        child: Center(
          child: Icon(
            folderIconData(iconKey),
            size: size * 0.46,
            color: _iconColor(scheme, tint, preset),
          ),
        ),
      );
    }
    if (preset == 3) {
      // Soft Depth 3D: мягкий объём, физические тени, без глянца.
      return Container(
        width: size,
        height: size,
        decoration: ShapeDecoration(
          shape: shape,
          color: tint.withValues(alpha: 0.08),
          shadows: settings.fxShadow
              ? Glass.depth(
                  enabled: true,
                  shadow: shadowColor,
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                )
              : [],
        ),
        child: Center(
          child: Icon(
            folderIconData(iconKey),
            size: size * 0.46,
            color: _iconColor(scheme, tint, preset),
          ),
        ),
      );
    }
    // Flat Precision: чистый плоский вектор без теней и градиентов.
    return Container(
      width: size,
      height: size,
      decoration: ShapeDecoration(shape: shape, color: Colors.transparent),
      child: Center(
        child: Icon(
          folderIconData(iconKey),
          size: size * 0.46,
          color: _iconColor(scheme, tint, preset),
        ),
      ),
    );
  }

  Color _iconColor(ColorScheme scheme, Color tint, int preset) {
    // Выбираем контрастный цвет иконки относительно фона плитки,
    // чтобы иконка была видна на любом цвете папки (светлом и тёмном).
    final luminance = tint.computeLuminance();
    final isLight = luminance > 0.5;
    final darkIcon = Colors.black87;
    final lightIcon = Colors.white;

    if (preset == 1) return lightIcon;
    if (preset == 2) return lightIcon; // тёмный фон плитки
    if (preset == 3) return isLight ? darkIcon : lightIcon;
    if (preset == 4) return isLight ? darkIcon : lightIcon;
    return isLight ? darkIcon : lightIcon; // пресет 0 (Glass) и по умолчанию
  }

  /// Анодированный алюминий: контур + гравированный символ с бликом.
  Widget _metalTile(
    BuildContext context,
    double size,
    ShapeBorder shape,
    Color tint,
    Color shadowColor,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final bevel = settings.fxShadow && settings.fxSpecular;
    return Container(
      width: size,
      height: size,
      decoration: ShapeDecoration(
        shape: shape,
        gradient: bevel
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: 0.22),
                  const Color(0xFF2A343E),
                  Colors.black.withValues(alpha: 0.35),
                ],
              )
            : null,
        color: bevel ? null : const Color(0xFF2A343E),
        shadows: settings.fxShadow
            ? Glass.depth(enabled: true, shadow: shadowColor)
            : [],
      ),
      child: Center(
        child: Icon(
          folderIconData(iconKey),
          size: size * 0.46,
          color: Colors.white.withValues(alpha: 0.9),
        ),
      ),
    );
  }
}

/// Приподнятая стеклянная подложка с увеличенным Z-индексом для выбранной
/// иконки папки: мягкая глубокая тень снизу, внутренний световой контур и
/// сдержанная подсветка в тон цвета папки.
class SelectedIconMount extends StatelessWidget {
  final Widget child;
  final Color color;
  final AppSettings settings;
  final double size;

  const SelectedIconMount({
    super.key,
    required this.child,
    required this.color,
    required this.settings,
    this.size = 70,
  });

  @override
  Widget build(BuildContext context) {
    final shadow = settings.fxShadow
        ? color.withValues(alpha: 0.30)
        : Colors.transparent;
    return Container(
      width: size,
      height: size,
      decoration: ShapeDecoration(
        shape: tileShapeBorder(
          tileShapeFromIndex(settings.fxTileShape),
          size * 0.30,
        ),
        color: color.withValues(alpha: 0.10),
        shadows: settings.fxShadow
            ? Glass.depth(
                enabled: true,
                shadow: shadow,
                blurRadius: 14,
                offset: const Offset(0, 6),
              )
            : [],
      ),
      child: Center(child: child),
    );
  }
}
