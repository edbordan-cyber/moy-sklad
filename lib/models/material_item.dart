import '../utils.dart';

/// Материал на общем складе.
class MaterialItem {
  final String id;
  final String name;
  final String unit;
  final double stock;
  final double price;
  final double minThreshold;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// ID категории материала (null — без категории).
  final String? categoryId;

  /// Теги совместимости через запятую (используются для автозаполнения).
  final String compatibilityTags;

  /// Имена файлов фотографий во внутренней папке material_photos.
  final List<String> photos;

  /// Порядок сортировки в списке склада (меньше = выше).
  final int sortOrder;

  const MaterialItem({
    required this.id,
    required this.name,
    required this.unit,
    required this.stock,
    required this.price,
    required this.minThreshold,
    required this.createdAt,
    required this.updatedAt,
    this.categoryId,
    this.compatibilityTags = '',
    this.photos = const [],
    this.sortOrder = 0,
  });

  List<String> get tagList => parseTags(compatibilityTags);

  factory MaterialItem.create({
    required String name,
    required String unit,
    required double stock,
    required double price,
    required double minThreshold,
    String? categoryId,
    String compatibilityTags = '',
    List<String> photos = const [],
    int sortOrder = 0,
  }) {
    final now = DateTime.now();
    return MaterialItem(
      id: newId(),
      name: name.trim(),
      unit: unit,
      stock: stock,
      price: price,
      minThreshold: minThreshold,
      createdAt: now,
      updatedAt: now,
      categoryId: categoryId,
      compatibilityTags: compatibilityTags.trim(),
      photos: List.unmodifiable(photos),
      sortOrder: sortOrder,
    );
  }

  /// Остаток меньше или равен порогу (в том числе ушёл в минус).
  /// Учитывается только если minThreshold > 0.
  bool get isLow => minThreshold > 0 && stock <= minThreshold;

  double get stockValue => stock * price;

  MaterialItem copyWith({
    String? name,
    String? unit,
    double? stock,
    double? price,
    double? minThreshold,
    String? categoryId,
    bool clearCategory = false,
    String? compatibilityTags,
    List<String>? photos,
    int? sortOrder,
  }) {
    return MaterialItem(
      id: id,
      name: name ?? this.name,
      unit: unit ?? this.unit,
      stock: stock ?? this.stock,
      price: price ?? this.price,
      minThreshold: minThreshold ?? this.minThreshold,
      createdAt: createdAt,
      updatedAt: DateTime.now(),
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      compatibilityTags: compatibilityTags ?? this.compatibilityTags,
      photos: photos == null ? this.photos : List.unmodifiable(photos),
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'unit': unit,
    'stock': stock,
    'price': price,
    'min_threshold': minThreshold,
    'created_at': createdAt.millisecondsSinceEpoch,
    'updated_at': updatedAt.millisecondsSinceEpoch,
    'category_id': categoryId,
    'compat_tags': compatibilityTags,
    'photo_names': photos.join(','),
    'sort_order': sortOrder,
  };

  factory MaterialItem.fromMap(Map<String, Object?> m) => MaterialItem(
    id: m['id'] as String,
    name: m['name'] as String,
    unit: m['unit'] as String,
    stock: (m['stock'] as num?)?.toDouble() ?? 0,
    price: (m['price'] as num?)?.toDouble() ?? 0,
    minThreshold: (m['min_threshold'] as num?)?.toDouble() ?? 0,
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      (m['created_at'] as num?)?.toInt() ?? 0,
    ),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(
      (m['updated_at'] as num?)?.toInt() ?? 0,
    ),
    categoryId: m['category_id'] as String?,
    compatibilityTags: (m['compat_tags'] as String?) ?? '',
    photos: parseTags((m['photo_names'] as String?) ?? ''),
    sortOrder: (m['sort_order'] as num?)?.toInt() ?? 0,
  );
}
