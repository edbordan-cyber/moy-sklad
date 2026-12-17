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

  /// Марка автомобиля, к которой привязана папка (опционально).
  final String? make;

  /// Модель автомобиля, к которой привязана папка (опционально).
  final String? model;

  /// Порядок сортировки внутри одного уровня (меньше = выше).
  final int sortOrder;

  /// Имя файла кастомной иконки (фото) папки во внутренней папке category_photos.
  final String? photo;

  const ProductCategory({
    required this.id,
    required this.name,
    this.parentId,
    required this.level,
    required this.createdAt,
    this.icon = 'folder',
    this.colorValue,
    this.make,
    this.model,
    this.sortOrder = 0,
    this.photo,
  });

  factory ProductCategory.create({
    required String name,
    String? parentId,
    required int level,
    String icon = 'folder',
    int? colorValue,
    String? make,
    String? model,
    int sortOrder = 0,
    String? photo,
  }) {
    return ProductCategory(
      id: newId(),
      name: name.trim(),
      parentId: parentId,
      level: level,
      createdAt: DateTime.now(),
      icon: icon,
      colorValue: colorValue,
      make: make,
      model: model,
      sortOrder: sortOrder,
      photo: photo,
    );
  }

  ProductCategory copyWith({
    String? name,
    String? parentId,
    int? level,
    String? icon,
    int? colorValue,
    String? make,
    String? model,
    int? sortOrder,
    String? photo,
    bool clearColor = false,
    bool clearParent = false,
    bool clearCar = false,
    bool clearPhoto = false,
  }) => ProductCategory(
    id: id,
    name: name ?? this.name,
    parentId: clearParent ? null : (parentId ?? this.parentId),
    level: level ?? this.level,
    createdAt: createdAt,
    icon: icon ?? this.icon,
    colorValue: clearColor ? null : (colorValue ?? this.colorValue),
    make: clearCar ? null : (make ?? this.make),
    model: clearCar ? null : (model ?? this.model),
    sortOrder: sortOrder ?? this.sortOrder,
    photo: clearPhoto ? null : (photo ?? this.photo),
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'parent_id': parentId,
    'level': level,
    'created_at': createdAt.millisecondsSinceEpoch,
    'icon': icon,
    'color': colorValue,
    'make': make,
    'model': model,
    'sort_order': sortOrder,
    'photo': photo,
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
    make: m['make'] as String?,
    model: m['model'] as String?,
    sortOrder: (m['sort_order'] as num?)?.toInt() ?? 0,
    photo: m['photo'] as String?,
  );
}
