import 'package:flutter/foundation.dart';

import '../models/app_settings.dart';
import '../models/material_category.dart';
import '../models/material_item.dart';
import '../models/order_item.dart';
import '../models/product.dart';
import '../models/product_category.dart';
import '../models/production_record.dart';
import '../services/photo_service.dart';
import 'app_database.dart';

/// Вся логика приложения в одном месте: экраны только читают состояние
/// и вызывают методы, БД остаётся единственным источником правды.
class AppStore extends ChangeNotifier {
  final AppDatabase _db = AppDatabase.instance;

  List<MaterialItem> materials = const [];
  List<Product> products = const [];
  List<ProductionRecord> records = const [];
  List<MaterialCategory> materialCategories = const [];
  List<ProductCategory> productCategories = const [];
  List<OrderItem> orderItems = const [];
  AppSettings settings = const AppSettings();

  bool loading = true;
  String? error;

  Future<void> load() async {
    loading = true;
    notifyListeners();
    try {
      await _reload();
      error = null;
    } catch (e) {
      error = e.toString();
    }
    loading = false;
    notifyListeners();
  }

  Future<void> reload() async {
    await _reload();
    notifyListeners();
  }

  Future<void> _reload() async {
    materials = await _db.getMaterials();
    products = await _db.getProducts();
    records = await _db.getRecords();
    materialCategories = await _db.getMaterialCategories();
    productCategories = await _db.getProductCategories();
    orderItems = await _db.getOrderItems();
    settings = await _db.getSettings();
  }

  MaterialItem? materialById(String id) {
    for (final item in materials) {
      if (item.id == id) return item;
    }
    return null;
  }

  Product? productById(String id) {
    for (final item in products) {
      if (item.id == id) return item;
    }
    return null;
  }

  MaterialCategory? materialCategoryById(String id) {
    for (final item in materialCategories) {
      if (item.id == id) return item;
    }
    return null;
  }

  ProductCategory? productCategoryById(String id) {
    for (final item in productCategories) {
      if (item.id == id) return item;
    }
    return null;
  }

  List<ProductCategory> productSubcategories(String? parentId) {
    if (parentId == null) {
      return productCategories
          .where((c) => c.level == 0)
          .toList(growable: false);
    }
    return productCategories
        .where((c) => c.parentId == parentId)
        .toList(growable: false);
  }

  List<OrderItem> get orderItemsInOrder =>
      orderItems.where((o) => !o.isShipping).toList(growable: false);

  List<OrderItem> get orderItemsInShipping =>
      orderItems.where((o) => o.isShipping).toList(growable: false);

  List<MaterialItem> get lowStockMaterials =>
      materials.where((m) => m.isLow).toList(growable: false);

  // ---------------------------------------------------------------- материалы
  Future<void> saveMaterial(MaterialItem item) async {
    final existing = materialById(item.id);
    if (existing == null) {
      await _db.insertMaterial(item);
    } else {
      await _db.updateMaterial(item);
    }
    await reload();
  }

  Future<void> deleteMaterial(String id) async {
    final used = await _db.countComponentsForMaterial(id);
    if (used > 0) {
      throw StateError(
        'Материал используется в $used изделиях. Сначала уберите его из калькуляции.',
      );
    }
    await _db.deleteMaterial(id);
    await reload();
  }

  /// Возвращает имена позиций, у которых остаток стал ниже порога.
  Future<List<String>> adjustStock(String id, double delta) async {
    await _db.adjustStock(id, delta);
    await reload();
    return lowStockMaterials.map((m) => m.name).toList(growable: false);
  }

  // ---------------------------------------------------------------- изделия
  Future<void> saveProduct(Product product) async {
    await _db.saveProduct(product);
    await reload();
    await PhotoService.instance.keepOnlyPhotos(
      products.expand((item) => item.photos),
    );
  }

  Future<void> deleteProduct(Product product) async {
    await _db.deleteProduct(product.id);
    await reload();
    await PhotoService.instance.keepOnlyPhotos(
      products.expand((item) => item.photos),
    );
  }

  Future<ProductionResult> produce(Product product, int quantity) async {
    final fresh = await _db.getProduct(product.id);
    final result = await _db.produce(fresh ?? product, quantity);
    await reload();
    return result;
  }

  // ---------------------------------------------------------------- категории материалов
  Future<void> saveMaterialCategory(MaterialCategory item) async {
    final existing = materialCategoryById(item.id);
    if (existing == null) {
      await _db.insertMaterialCategory(item);
    } else {
      await _db.updateMaterialCategory(item);
    }
    await reload();
  }

  Future<void> deleteMaterialCategory(String id) async {
    await _db.deleteMaterialCategory(id);
    await reload();
  }

  // ---------------------------------------------------------------- категории каталога
  Future<void> saveProductCategory(ProductCategory item) async {
    final existing = productCategoryById(item.id);
    if (existing == null) {
      await _db.insertProductCategory(item);
    } else {
      await _db.updateProductCategory(item);
    }
    await reload();
  }

  Future<void> deleteProductCategory(String id) async {
    await _db.deleteProductCategory(id);
    await reload();
  }

  // ---------------------------------------------------------------- заказы
  Future<void> saveOrderItem(OrderItem item) async {
    final existing = _findOrderItem(item.id);
    if (existing == null) {
      await _db.insertOrderItem(item);
    } else {
      await _db.updateOrderItem(item);
    }
    await reload();
  }

  OrderItem? _findOrderItem(String id) {
    for (final o in orderItems) {
      if (o.id == id) return o;
    }
    return null;
  }

  Future<void> deleteOrderItem(String id) async {
    await _db.deleteOrderItem(id);
    await reload();
  }

  Future<void> toggleOrderItemPaid(String id, bool isPaid) async {
    final item = _findOrderItem(id);
    if (item == null) return;
    await _db.updateOrderItem(item.copyWith(isPaid: isPaid));
    await reload();
  }

  Future<void> moveOrderItemToShipping(String id) async {
    await _db.moveOrderItem(id, true);
    await reload();
  }

  Future<void> moveOrderItemToOrder(String id) async {
    await _db.moveOrderItem(id, false);
    await reload();
  }

  // ---------------------------------------------------------------- настройки
  Future<void> updateSettings(AppSettings value) async {
    final oldFile = settings.soundFile;
    await _db.saveSettings(value);
    if (oldFile != null && oldFile != value.soundFile) {
      await PhotoService.instance.deleteSound(oldFile);
    }
    await reload();
  }

  Future<void> restoreFinished() async {
    await _db.reopen();
    await reload();
  }
}
