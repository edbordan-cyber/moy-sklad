import 'package:flutter/foundation.dart';

import '../models/app_settings.dart';
import '../models/calendar_event.dart';
import '../models/material_category.dart';
import '../models/material_item.dart';
import '../models/order_item.dart';
import '../models/product.dart';
import '../models/product_category.dart';
import '../models/production_record.dart';
import '../services/notification_service.dart';
import '../services/photo_service.dart';
import '../utils.dart';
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
  List<CalendarEvent> calendarEvents = const [];
  Map<String, List<String>> materialFolderLinks = const {};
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
    calendarEvents = await _db.getCalendarEvents();
    materialFolderLinks = await _db.getMaterialFolderLinks();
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

  /// Корневые папки каталога (parentId == null).
  List<ProductCategory> get rootProductCategories => productSubcategories(null);

  /// Изделия без папки (categoryId == null и нет совместимости).
  List<Product> get rootProducts =>
      products.where((p) => p.categoryId == null && p.compatibleCategoryIds.isEmpty).toList();

  /// Дочерние папки указанной папки (null — корневые). Любая глубина вложенности.
  List<ProductCategory> productSubcategories(String? parentId) {
    final list = productCategories
        .where((c) => c.parentId == parentId)
        .toList();
    list.sort((a, b) {
      final byOrder = a.sortOrder.compareTo(b.sortOrder);
      if (byOrder != 0) return byOrder;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return List.unmodifiable(list);
  }

  /// Переместить папку вверх/вниз среди соседей того же уровня.
  Future<void> moveProductCategory(String id, int delta) async {
    final cat = productCategoryById(id);
    if (cat == null) return;
    final siblings = productSubcategories(cat.parentId);
    final index = siblings.indexWhere((c) => c.id == id);
    final target = index + delta;
    if (index < 0 || target < 0 || target >= siblings.length) return;
    final reordered = List<ProductCategory>.from(siblings);
    final item = reordered.removeAt(index);
    reordered.insert(target, item);
    for (var i = 0; i < reordered.length; i++) {
      final c = reordered[i];
      if (c.sortOrder != i) {
        await _db.updateProductCategory(c.copyWith(sortOrder: i));
      }
    }
    await reload();
  }

  /// Переместить папку к новому родителю (null — в корень).
  Future<void> moveProductCategoryToParent(String id, String? newParentId) async {
    final cat = productCategoryById(id);
    if (cat == null) return;
    // Prevent moving into own descendants
    final descendants = productCategoryDescendantIds(id);
    if (newParentId != null && descendants.contains(newParentId)) return;
    await _db.updateProductCategory(cat.copyWith(parentId: newParentId));
    await reload();
  }

  /// Сохранить порядок папок после drag-and-drop в пределах одного родителя.
  Future<void> reorderProductCategories(
    String? parentId,
    int oldIndex,
    int newIndex,
  ) async {
    final siblings = productSubcategories(parentId).toList();
    if (oldIndex < 0 || oldIndex >= siblings.length) return;
    if (newIndex < 0 || newIndex > siblings.length) return;
    var target = newIndex;
    if (oldIndex < target) target -= 1;
    if (oldIndex == target) return;
    final item = siblings.removeAt(oldIndex);
    siblings.insert(target, item);
    for (var i = 0; i < siblings.length; i++) {
      final c = siblings[i];
      if (c.sortOrder != i) {
        await _db.updateProductCategory(c.copyWith(sortOrder: i));
      }
    }
    await reload();
  }

  /// Глубина папки (0 — корневая), вычисляется по цепочке родителей.
  int productCategoryDepth(ProductCategory cat) {
    var depth = 0;
    var current = cat;
    final seen = <String>{};
    while (current.parentId != null && seen.add(current.id)) {
      final parent = productCategoryById(current.parentId!);
      if (parent == null) break;
      depth++;
      current = parent;
    }
    return depth;
  }

  /// Путь папки от корня до самой папки (для хлебных крошек и выбора дерева).
  List<ProductCategory> productCategoryPath(ProductCategory cat) {
    final path = <ProductCategory>[];
    var current = cat;
    final seen = <String>{};
    while (seen.add(current.id)) {
      path.insert(0, current);
      final parentId = current.parentId;
      if (parentId == null) break;
      final parent = productCategoryById(parentId);
      if (parent == null) break;
      current = parent;
    }
    return path;
  }

  /// Все папки-потомки (без самой папки).
  Set<String> productCategoryDescendantIds(String id) {
    final result = <String>{};
    final queue = <String>[id];
    while (queue.isNotEmpty) {
      final current = queue.removeAt(0);
      for (final c in productCategories) {
        if (c.parentId == current && result.add(c.id)) {
          queue.add(c.id);
        }
      }
    }
    return result;
  }

  bool _productInCategory(Product p, String categoryId) {
    return p.categoryId == categoryId ||
        p.compatibleCategoryIds.contains(categoryId);
  }

  /// Количество изделий непосредственно в папке (включая совместимость).
  int productsInCategory(String categoryId) =>
      products.where((p) => _productInCategory(p, categoryId)).length;

  /// Количество изделий во всём поддереве папки (включая вложенные и совместимость).
  int productsInSubtree(String categoryId) {
    final ids = productCategoryDescendantIds(categoryId)..add(categoryId);
    return products.where((p) {
      if (p.categoryId != null && ids.contains(p.categoryId)) return true;
      return p.compatibleCategoryIds.any(ids.contains);
    }).length;
  }

  List<Product> productsInCategoryList(String categoryId) {
    return products
        .where((p) => _productInCategory(p, categoryId))
        .toList(growable: false);
  }

  /// Привязки материалов к папкам каталога (только ссылки, без дубликатов).
  bool isMaterialInCategory(String materialId, String categoryId) =>
      (materialFolderLinks[materialId] ?? const []).contains(categoryId);

  List<MaterialItem> materialsInCategoryList(String categoryId) {
    return materials
        .where((m) => isMaterialInCategory(m.id, categoryId))
        .toList(growable: false);
  }

  int materialsInCategory(String categoryId) =>
      materialsInCategoryList(categoryId).length;

  int materialsInSubtree(String categoryId) {
    final ids = productCategoryDescendantIds(categoryId)..add(categoryId);
    return materials
        .where((m) => (materialFolderLinks[m.id] ?? const []).any(ids.contains))
        .length;
  }

  /// Добавляет ссылки существующих изделий на папку каталога.
  /// Не создаёт новых записей и не меняет остатки, цены и другие привязки.
  Future<void> linkProductsToCategory(
    List<String> productIds,
    String categoryId,
  ) async {
    var changed = false;
    for (final id in productIds) {
      final product = productById(id);
      if (product == null) continue;
      if (product.categoryId == categoryId ||
          product.compatibleCategoryIds.contains(categoryId)) {
        continue;
      }
      await _db.saveProduct(
        product.copyWith(
          compatibleCategoryIds: [...product.compatibleCategoryIds, categoryId],
        ),
      );
      changed = true;
    }
    if (changed) await reload();
  }

  /// Добавляет ссылки существующих материалов на папку каталога.
  Future<void> linkMaterialsToCategory(
    List<String> materialIds,
    String categoryId,
  ) async {
    if (materialIds.isEmpty) return;
    await _db.linkMaterialsToCategory(materialIds, categoryId);
    await reload();
  }

  /// Убирает ссылку материала только из указанной папки.
  Future<void> unlinkMaterialFromCategory(
    String materialId,
    String categoryId,
  ) async {
    await _db.unlinkMaterialFromCategory(materialId, categoryId);
    await reload();
  }

  /// Папки в порядке обхода дерева (для диалогов выбора родителя).
  List<ProductCategory> productCategoriesTreeOrder() {
    final result = <ProductCategory>[];
    void visit(String? parentId) {
      for (final c in productSubcategories(parentId)) {
        result.add(c);
        visit(c.id);
      }
    }

    visit(null);
    return result;
  }

  List<OrderItem> get orderItemsInOrder =>
      orderItems.where((o) => !o.isShipping).toList(growable: false);

  List<OrderItem> get orderItemsInShipping =>
      orderItems.where((o) => o.isShipping).toList(growable: false);

  List<MaterialItem> get lowStockMaterials =>
      materials.where((m) => m.isLow).toList(growable: false);

  /// Готовые изделия, чей запас достиг минимального порога или ниже.
  List<Product> get lowFinishedProducts =>
      products.where((p) => p.isLowFinished).toList(growable: false);

  /// Все позиции ниже порога (материалы + готовые изделия) — для тревоги.
  List<String> get allLowStockNames => [
    ...lowStockMaterials.map((m) => m.name),
    ...lowFinishedProducts.map((p) => p.name),
  ];

  // ---------------------------------------------------------------- материалы
  /// Удаляет фото, которые больше не привязаны ни к одному материалу.
  Future<void> _cleanupMaterialPhotos() async {
    await PhotoService.instance.keepOnlyMaterialPhotos(
      materials.expand((item) => item.photos),
    );
  }

  Future<void> saveMaterial(MaterialItem item) async {
    final existing = materialById(item.id);
    if (existing == null) {
      final maxOrder = materials.isEmpty
          ? -1
          : materials.map((m) => m.sortOrder).reduce((a, b) => a > b ? a : b);
      await _db.insertMaterial(item.copyWith(sortOrder: maxOrder + 1));
    } else {
      await _db.updateMaterial(item);
    }
    await reload();
    await _cleanupMaterialPhotos();
  }

  /// Перемещение материала в пределах видимого списка (учитывает фильтр категории).
  Future<void> moveMaterialInVisibleList(
    String id,
    int delta,
    List<String> visibleIds,
  ) async {
    final index = visibleIds.indexOf(id);
    final target = index + delta;
    if (index < 0 || target < 0 || target >= visibleIds.length) return;
    final ordered = visibleIds
        .map((e) => materialById(e))
        .whereType<MaterialItem>()
        .toList();
    if (ordered.length != visibleIds.length) return;
    final slots = ordered.map((e) => e.sortOrder).toList()..sort();
    final moved = ordered.removeAt(index);
    ordered.insert(target, moved);
    for (var i = 0; i < ordered.length; i++) {
      final item = ordered[i];
      final newOrder = slots[i];
      if (item.sortOrder != newOrder || item.id == id) {
        await _db.updateMaterial(item.copyWith(sortOrder: newOrder));
      }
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
    await _cleanupMaterialPhotos();
  }

  /// Возвращает имена позиций, у которых остаток стал ниже порога.
  Future<List<String>> adjustStock(String id, double delta) async {
    await _db.adjustStock(id, delta);
    await reload();
    return lowStockMaterials.map((m) => m.name).toList(growable: false);
  }

  /// Изменение остатка готового изделия. Возвращает имена позиций ниже порога.
  Future<List<String>> adjustProductStock(String id, double delta) async {
    await _db.adjustProductStock(id, delta);
    await reload();
    return lowFinishedProducts.map((p) => p.name).toList(growable: false);
  }

  /// Удаление записи истории (опционально — с возвратом материалов на склад).
  Future<void> deleteRecord(String id, {required bool restoreStock}) async {
    await _db.deleteRecord(id, restoreStock: restoreStock);
    await reload();
  }

  // ---------------------------------------------------------------- изделия
  /// При включённой настройке деталь наследует теги от всех связанных
  /// материалов-компонентов и двигателей/совместимых изделий.
  Product _withInheritedTags(Product product) {
    if (!settings.autoFillCompatibility) return product;
    final groups = <String>[product.compatibilityTags];
    for (final component in product.components) {
      final material = materialById(component.materialId);
      if (material != null) groups.add(material.compatibilityTags);
    }
    for (final id in [...product.engineIds, ...product.compatibleProductIds]) {
      final linked = productById(id);
      if (linked != null) groups.add(linked.compatibilityTags);
    }
    final merged = mergeTags(groups);
    if (merged.isEmpty) return product;
    return product.copyWith(compatibilityTags: merged.join(', '));
  }

  Future<void> saveProduct(Product product) async {
    final existing = productById(product.id);
    final toSave = existing == null
        ? product.copyWith(
            sortOrder: products.isEmpty
                ? 0
                : products
                          .map((p) => p.sortOrder)
                          .reduce((a, b) => a > b ? a : b) +
                      1,
          )
        : product;
    await _db.saveProduct(_withInheritedTags(toSave));
    await reload();
    await PhotoService.instance.keepOnlyPhotos(
      products.expand((item) => item.photos),
    );
  }

  /// Перемещение готового изделия в пределах видимого списка.
  Future<void> moveProductInVisibleList(
    String id,
    int delta,
    List<String> visibleIds,
  ) async {
    final index = visibleIds.indexOf(id);
    final target = index + delta;
    if (index < 0 || target < 0 || target >= visibleIds.length) return;
    final ordered = visibleIds
        .map((e) => productById(e))
        .whereType<Product>()
        .toList();
    if (ordered.length != visibleIds.length) return;
    final slots = ordered.map((e) => e.sortOrder).toList()..sort();
    final moved = ordered.removeAt(index);
    ordered.insert(target, moved);
    for (var i = 0; i < ordered.length; i++) {
      final item = ordered[i];
      final newOrder = slots[i];
      if (item.sortOrder != newOrder || item.id == id) {
        await _db.saveProduct(item.copyWith(sortOrder: newOrder));
      }
    }
    await reload();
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
    final cat = productCategoryById(id);
    if (cat != null && cat.photo != null) {
      await PhotoService.instance.deleteCategoryPhoto(cat.photo!);
    }
    await _db.deleteProductCategory(id);
    await reload();
  }

  // ---------------------------------------------------------------- заказы
  Future<void> saveOrderItem(OrderItem item) async {
    final existing = _findOrderItem(item.id);
    final toSave = existing == null
        ? item.copyWith(
            sortOrder: orderItemsInShipping.isEmpty
                ? 0
                : orderItemsInShipping
                          .map((o) => o.sortOrder)
                          .reduce((a, b) => a > b ? a : b) +
                      1,
          )
        : item;
    if (existing == null) {
      await _db.insertOrderItem(toSave);
    } else {
      await _db.updateOrderItem(toSave);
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

  /// Переместить позицию вверх/вниз в разделе «Готово к отгрузке» на delta
  /// позиций (delta = +1 — вниз, -1 — вверх). Сохраняет новый порядок в БД.
  Future<void> moveOrderItem(String id, int delta) async {
    final visible = orderItemsInShipping;
    final index = visible.indexWhere((o) => o.id == id);
    final target = index + delta;
    if (index < 0 || target < 0 || target >= visible.length) return;
    final ordered = List<OrderItem>.from(visible);
    final item = ordered.removeAt(index);
    ordered.insert(target, item);
    final slots = ordered.map((o) => o.sortOrder).toList()..sort();
    var changed = false;
    for (var i = 0; i < ordered.length; i++) {
      final o = ordered[i];
      final newOrder = slots[i];
      if (o.sortOrder != newOrder || o.id == id) {
        await _db.updateOrderItem(o.copyWith(sortOrder: newOrder));
        changed = true;
      }
    }
    if (changed) await reload();
  }

  Future<void> toggleOrderItemPaid(String id, bool isPaid) async {
    final item = _findOrderItem(id);
    if (item == null) return;
    await _db.updateOrderItem(item.copyWith(isPaid: isPaid));
    await reload();
  }

  /// Цикл статуса оплаты: Не оплачено → Частично → Оплачено → Не оплачено.
  Future<void> cycleOrderPayStatus(String id) async {
    final item = _findOrderItem(id);
    if (item == null) return;
    final next = switch (item.payStatus) {
      kPayUnpaid => kPayPartial,
      kPayPartial => kPayPaid,
      _ => kPayUnpaid,
    };
    await _db.updateOrderItem(item.copyWith(payStatus: next));
    await reload();
  }

  /// Цикл статуса наличия: В наличии → В производстве → Ожидает → В наличии.
  Future<void> cycleOrderAvailStatus(String id) async {
    final item = _findOrderItem(id);
    if (item == null) return;
    final next = switch (item.availStatus) {
      kAvailInStock => kAvailInProduction,
      kAvailInProduction => kAvailWaiting,
      _ => kAvailInStock,
    };
    await _db.updateOrderItem(item.copyWith(availStatus: next));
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

  // ---------------------------------------------------------------- календарь
  Future<void> saveCalendarEvent(CalendarEvent event) async {
    await _db.saveCalendarEvent(event);
    await NotificationService.instance.scheduleEvent(event);
    await reload();
  }

  Future<void> deleteCalendarEvent(CalendarEvent event) async {
    await _db.deleteCalendarEvent(event.id);
    await NotificationService.instance.cancelEvent(event.notificationId);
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
