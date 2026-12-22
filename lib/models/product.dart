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

/// Пункт работы/зарплаты в калькуляции изделия.
/// Не привязан к складу, не списывается, только учитывается в себестоимости.
class ProductWorkItem {
  final String id;
  final String name; // Наименование / Сотрудник (Вова, Эдик, Сварка...)
  final double amount; // Стоимость работы за 1 изделие

  const ProductWorkItem({
    required this.id,
    required this.name,
    required this.amount,
  });

  factory ProductWorkItem.create({
    required String name,
    required double amount,
  }) {
    return ProductWorkItem(id: newId(), name: name.trim(), amount: amount);
  }

  ProductWorkItem copyWith({String? name, double? amount}) => ProductWorkItem(
    id: id,
    name: name ?? this.name,
    amount: amount ?? this.amount,
  );

  Map<String, Object?> toMap({required String productId, required int order}) =>
      {
        'id': id,
        'product_id': productId,
        'name': name,
        'amount': amount,
        'sort_order': order,
      };

  factory ProductWorkItem.fromMap(Map<String, Object?> m) => ProductWorkItem(
    id: m['id'] as String,
    name: (m['name'] as String?) ?? '',
    amount: (m['amount'] as num?)?.toDouble() ?? 0,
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
  final List<ProductWorkItem> workItems;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// ID категории каталога (null — без категории).
  final String? categoryId;

  /// Артикул / код детали. Участвует в поиске.
  final String article;

  /// Обычная (розничная) и оптовая цены. null — поле не заполнено.
  final double? regularPrice;
  final double? wholesalePrice;

  /// Теги совместимости через запятую.
  final String compatibilityTags;

  /// Двигатели, привязанные к этой детали (двусторонняя связь).
  final List<String> engineIds;

  /// Детали, для которых это изделие указано как двигатель.
  final List<String> compatibleProductIds;

  /// Остаток готового запаса (пополняется производством и вручную).
  final double stock;

  /// Минимальный порог готового запаса: при stock < minStock — подсветка/тревога.
  final double minStock;

  /// ID папок каталога, в которых отображается это изделие (для нескольких папок).
  final List<String> compatibleCategoryIds;

  /// Порядок сортировки в общем списке склада (меньше = выше).
  final int sortOrder;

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
    this.article = '',
    this.regularPrice,
    this.wholesalePrice,
    this.compatibilityTags = '',
    this.engineIds = const [],
    this.compatibleProductIds = const [],
    this.compatibleCategoryIds = const [],
    this.stock = 0,
    this.minStock = 0,
    this.sortOrder = 0,
    this.workItems = const [],
  });

  /// Изделие ниже минимального порога: строго stock < minStock.
  /// Порог 0 (или отрицательный) означает «контроль не включён» — не подсвечиваем.
  bool get isLowFinished => minStock > 0 && stock < minStock;

  List<String> get tagList => parseTags(compatibilityTags);

  /// Цена для калькуляции: обычная, либо прежняя цена продажи старых записей.
  double get effectiveRegularPrice => regularPrice ?? salePrice;

  factory Product.create({
    required String name,
    required String description,
    required double salePrice,
    String? categoryId,
    String article = '',
    double? regularPrice,
    double? wholesalePrice,
    String compatibilityTags = '',
    List<String> engineIds = const [],
    List<String> compatibleProductIds = const [],
    int sortOrder = 0,
  }) {
    final now = DateTime.now();
    return Product(
      id: newId(),
      name: name.trim(),
      description: description.trim(),
      salePrice: salePrice,
      photos: const [],
      components: const [],
      workItems: const [],
      createdAt: now,
      updatedAt: now,
      categoryId: categoryId,
      article: article.trim(),
      regularPrice: regularPrice,
      wholesalePrice: wholesalePrice,
      compatibilityTags: compatibilityTags.trim(),
      engineIds: engineIds,
      compatibleProductIds: compatibleProductIds,
      sortOrder: sortOrder,
    );
  }

  /// Себестоимость по актуальным ценам со склада (материалы + работа).
  double get cost =>
      components.fold(0.0, (sum, c) => sum + c.amount) +
      workItems.fold(0.0, (sum, w) => sum + w.amount);

  double get profit => salePrice - cost;

  Product copyWith({
    String? name,
    String? description,
    double? salePrice,
    List<String>? photos,
    List<ProductComponent>? components,
    List<ProductWorkItem>? workItems,
    String? categoryId,
    bool clearCategory = false,
    String? article,
    double? regularPrice,
    bool clearRegularPrice = false,
    double? wholesalePrice,
    bool clearWholesalePrice = false,
    String? compatibilityTags,
    List<String>? engineIds,
    List<String>? compatibleProductIds,
    List<String>? compatibleCategoryIds,
    double? stock,
    double? minStock,
    int? sortOrder,
  }) => Product(
    id: id,
    name: name ?? this.name,
    description: description ?? this.description,
    salePrice: salePrice ?? this.salePrice,
    photos: photos ?? this.photos,
    components: components ?? this.components,
    workItems: workItems ?? this.workItems,
    createdAt: createdAt,
    updatedAt: DateTime.now(),
    categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
    article: article ?? this.article,
    regularPrice: clearRegularPrice
        ? null
        : (regularPrice ?? this.regularPrice),
    wholesalePrice: clearWholesalePrice
        ? null
        : (wholesalePrice ?? this.wholesalePrice),
    compatibilityTags: compatibilityTags ?? this.compatibilityTags,
    engineIds: engineIds ?? this.engineIds,
    compatibleProductIds: compatibleProductIds ?? this.compatibleProductIds,
    compatibleCategoryIds: compatibleCategoryIds ?? this.compatibleCategoryIds,
    stock: stock ?? this.stock,
    minStock: minStock ?? this.minStock,
    sortOrder: sortOrder ?? this.sortOrder,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'description': description,
    'sale_price': salePrice,
    'created_at': createdAt.millisecondsSinceEpoch,
    'updated_at': updatedAt.millisecondsSinceEpoch,
    'category_id': categoryId,
    'article': article,
    'regular_price': regularPrice,
    'wholesale_price': wholesalePrice,
    'compat_tags': compatibilityTags,
    'stock': stock,
    'min_stock': minStock,
    'compat_category_ids': compatibleCategoryIds.join(','),
    'sort_order': sortOrder,
  };
}
