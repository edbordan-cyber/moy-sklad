import 'package:flutter/foundation.dart';

import '../models/app_settings.dart';
import '../models/material_item.dart';
import '../models/product.dart';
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

  List<MaterialItem> get lowStockMaterials =>
      materials.where((m) => m.isLow).toList(growable: false);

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
      throw StateError('Материал используется в $used изделиях. Сначала уберите его из калькуляции.');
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
