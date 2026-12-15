import '../utils.dart';

/// Узел дерева категорий каталога изделий.
/// Поддерживает вложенность не менее 3 уровней:
/// Категория (level=0) → Подкатегория (level=1) → Подкатегория (level=2).
class ProductCategory {
  final String id;
  final String name;

  /// Родительская категория (null для корневых категорий уровня 0).
  final String? parentId;

  /// Уровень вложенности: 0, 1, 2.
  final int level;
  final DateTime createdAt;

  const ProductCategory({
    required this.id,
    required this.name,
    this.parentId,
    required this.level,
    required this.createdAt,
  });

  factory ProductCategory.create({
    required String name,
    String? parentId,
    required int level,
  }) {
    return ProductCategory(
      id: newId(),
      name: name.trim(),
      parentId: parentId,
      level: level,
      createdAt: DateTime.now(),
    );
  }

  ProductCategory copyWith({String? name, String? parentId, int? level}) =>
      ProductCategory(
        id: id,
        name: name ?? this.name,
        parentId: parentId ?? this.parentId,
        level: level ?? this.level,
        createdAt: createdAt,
      );

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'parent_id': parentId,
    'level': level,
    'created_at': createdAt.millisecondsSinceEpoch,
  };

  factory ProductCategory.fromMap(Map<String, Object?> m) => ProductCategory(
    id: m['id'] as String,
    name: m['name'] as String,
    parentId: m['parent_id'] as String?,
    level: (m['level'] as num?)?.toInt() ?? 0,
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      (m['created_at'] as num?)?.toInt() ?? 0,
    ),
  );
}
