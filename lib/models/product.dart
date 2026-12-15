import '../utils.dart';
import 'material_item.dart';

/// Компонент калькуляции: материал и его расход на одно изделие.
class ProductComponent {
  final String id;
  final String materialId;
  final String materialName;
  final String unit;
  final double quantity;

  /// Актуальная цена material со склада (подставляется при загрузке из БД).
  final double price;

  const ProductComponent({
    required this.id,
    required this.materialId,
    required this.materialName,
    required this.unit,
    required this.quantity,
    required this.price,
  });

  factory ProductComponent.create({
    required MaterialItem material,
    required double quantity,
  }) {
    return ProductComponent(
      id: newId(),
      materialId: material.id,
      materialName: material.name,
      unit: material.unit,
      quantity: quantity,
      price: material.price,
    );
  }

  double get amount => quantity * price;

  ProductComponent copyWith({
    double? quantity,
    double? price,
    String? materialName,
    String? unit,
  }) => ProductComponent(
    id: id,
    materialId: materialId,
    materialName: materialName ?? this.materialName,
    unit: unit ?? this.unit,
    quantity: quantity ?? this.quantity,
    price: price ?? this.price,
  );

  Map<String, Object?> toMap({required String productId, required int order}) =>
      {
        'id': id,
        'product_id': productId,
        'material_id': materialId,
        'material_name': materialName,
        'unit': unit,
        'quantity': quantity,
        'price': price,
        'sort_order': order,
      };

  factory ProductComponent.fromMap(Map<String, Object?> m) => ProductComponent(
    id: m['id'] as String,
    materialId: (m['material_id'] as String?) ?? '',
    materialName: (m['material_name'] as String?) ?? '',
    unit: (m['unit'] as String?) ?? '',
    quantity: (m['quantity'] as num?)?.toDouble() ?? 0,
    price: (m['price'] as num?)?.toDouble() ?? 0,
  );
}

/// Готовое изделие / модель.
class Product {
  final String id;
  final String name;
  final String description;
  final double salePrice;
  final List<String> photos;
  final List<ProductComponent> components;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// ID категории каталога (null — без категории).
  final String? categoryId;

  const Product({
    required this.id,
    required this.name,
    required this.description,
    required this.salePrice,
    required this.photos,
    required this.components,
    required this.createdAt,
    required this.updatedAt,
    this.categoryId,
  });

  factory Product.create({
    required String name,
    required String description,
    required double salePrice,
    String? categoryId,
  }) {
    final now = DateTime.now();
    return Product(
      id: newId(),
      name: name.trim(),
      description: description.trim(),
      salePrice: salePrice,
      photos: const [],
      components: const [],
      createdAt: now,
      updatedAt: now,
      categoryId: categoryId,
    );
  }

  /// Себестоимость по актуальным ценам со склада.
  double get cost => components.fold(0.0, (sum, c) => sum + c.amount);

  double get profit => salePrice - cost;

  Product copyWith({
    String? name,
    String? description,
    double? salePrice,
    List<String>? photos,
    List<ProductComponent>? components,
    String? categoryId,
    bool clearCategory = false,
  }) => Product(
    id: id,
    name: name ?? this.name,
    description: description ?? this.description,
    salePrice: salePrice ?? this.salePrice,
    photos: photos ?? this.photos,
    components: components ?? this.components,
    createdAt: createdAt,
    updatedAt: DateTime.now(),
    categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'description': description,
    'sale_price': salePrice,
    'created_at': createdAt.millisecondsSinceEpoch,
    'updated_at': updatedAt.millisecondsSinceEpoch,
    'category_id': categoryId,
  };
}
