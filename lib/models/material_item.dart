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
    );
  }

  /// Остаток меньше или равен порогу (в том числе ушёл в минус).
  bool get isLow => stock <= minThreshold;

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
  );
}
