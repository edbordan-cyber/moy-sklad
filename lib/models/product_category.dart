import '../utils.dart';

/// Узел дерева категорий каталога изделий (папка).
/// Поддерживает неограниченную вложенность через [parentId]:
/// папки верхнего уровня имеют parentId == null.
class ProductCategory {
  final String id;
  final String name;

  /// Родительская папка (null для корневых папок).
  final String? parentId;

  /// Глубина вложенности (0 — корневая). Вычисляется при создании,
  /// хранится для сортировки; навигация опирается на [parentId].
  final int level;
  final DateTime createdAt;

  /// Ключ иконки папки (см. FolderIcon в UI): folder, car, engine, wrench, gear, bolt, wheel, turbo.
  final String icon;

  /// ARGB-цвет папки (null — цвет темы).
  final int? colorValue;

  const ProductCategory({
    required this.id,
    required this.name,
    this.parentId,
    required this.level,
    required this.createdAt,
    this.icon = 'folder',
    this.colorValue,
  });

  factory ProductCategory.create({
    required String name,
    String? parentId,
    required int level,
    String icon = 'folder',
    int? colorValue,
  }) {
    return ProductCategory(
      id: newId(),
      name: name.trim(),
      parentId: parentId,
      level: level,
      createdAt: DateTime.now(),
      icon: icon,
      colorValue: colorValue,
    );
  }

  ProductCategory copyWith({
    String? name,
    String? parentId,
    int? level,
    String? icon,
    int? colorValue,
    bool clearColor = false,
    bool clearParent = false,
  }) => ProductCategory(
    id: id,
    name: name ?? this.name,
    parentId: clearParent ? null : (parentId ?? this.parentId),
    level: level ?? this.level,
    createdAt: createdAt,
    icon: icon ?? this.icon,
    colorValue: clearColor ? null : (colorValue ?? this.colorValue),
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'parent_id': parentId,
    'level': level,
    'created_at': createdAt.millisecondsSinceEpoch,
    'icon': icon,
    'color': colorValue,
  };

  factory ProductCategory.fromMap(Map<String, Object?> m) => ProductCategory(
    id: m['id'] as String,
    name: m['name'] as String,
    parentId: m['parent_id'] as String?,
    level: (m['level'] as num?)?.toInt() ?? 0,
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      (m['created_at'] as num?)?.toInt() ?? 0,
    ),
    icon: m['icon'] as String? ?? 'folder',
    colorValue: (m['color'] as num?)?.toInt(),
  );
}
