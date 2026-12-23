import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/app_settings.dart';
import '../models/calendar_event.dart';
import '../models/material_category.dart';
import '../models/material_item.dart';
import '../models/order_item.dart';
import '../models/product.dart';
import '../models/product_category.dart';
import '../models/production_record.dart';
import '../utils.dart';

/// Единственная точка доступа к локальной SQLite-базе «Мой склад».
class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();

  Database? _db;
  Future<String>? _cachedPath;

  static const int schemaVersion = 16;
  static const String fileName = 'moy_sklad.db';

  Future<String> get path {
    _cachedPath ??= _resolvePath();
    return _cachedPath!;
  }

  Future<String> _resolvePath() async {
    final dir = await getApplicationSupportDirectory();
    if (!await dir.exists()) await dir.create(recursive: true);
    return p.join(dir.path, fileName);
  }

  /// Копирует заранее подготовленную базу данных из ассетов, если локальной базы нет.
  Future<void> _ensureDatabaseExists() async {
    final dbPath = await path;
    final file = File(dbPath);
    if (await file.exists()) return;
    
    // База не существует — копируем из ассетов
    final assetData = await rootBundle.load('assets/moy_sklad.db');
    final bytes = assetData.buffer.asUint8List();
    await file.writeAsBytes(bytes, flush: true);
  }

  Future<Database> get database async {
    final current = _db;
    if (current != null && current.isOpen) return current;
    await _ensureDatabaseExists();
    final opened = await openDatabase(
      await path,
      version: schemaVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onOpen: (db) async {
        // Защитная проверка при каждом открытии БД: гарантируем наличие всех
        // колонок таблицы materials, чтобы старые БД пользователей
        // не ломали сохранение материала (например, отсутствие compat_tags).
        await _applyV15Columns(db);
        await _applyV16Columns(db);
      },
      onCreate: (db, version) async {
        final batch = db.batch();
        for (final sql in _schema) {
          batch.execute(sql);
        }
        for (final sql in _schemaV2) {
          batch.execute(sql);
        }
        for (final sql in _schemaV3) {
          batch.execute(sql);
        }
        await batch.commit(noResult: true);
        await _applyV4Columns(db);
        await _applyV5Columns(db);
        await _applyV6Defaults();
        await _applyV7Columns(db);
        await _applyV8Columns(db);
        await _applyV9Columns(db);
        await _applyV10Columns(db);
        await _applyV11Columns(db);
        await _applyV12Columns(db);
        await _applyV13Columns(db);
        await _applyV14Columns(db);
        await _applyV15Columns(db);
        await _applyV16Columns(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        // Миграция с версии 1 на версию 2: новые таблицы и колонки.
        if (oldVersion < 2) {
          // Новые таблицы (CREATE IF NOT EXISTS — безопасно).
          for (final sql in _schemaV2) {
            await db.execute(sql);
          }
          // Новые колонки в существующих таблицах — мягко через PRAGMA.
          for (final (table, column, definition) in [
            ('materials', 'category_id', 'TEXT'),
            ('products', 'category_id', 'TEXT'),
            ('app_settings', 'theme_index', 'INTEGER DEFAULT 0'),
          ]) {
            final info = await db.rawQuery('PRAGMA table_info($table)');
            if (info.any((row) => row['name'] == column)) continue;
            await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
          }
        }
        // Миграция на версию 3: иконка и цвет папок каталога — мягко.
        if (oldVersion < 3) {
          for (final (table, column, definition) in [
            ('product_categories', 'icon', "TEXT DEFAULT 'folder'"),
            ('product_categories', 'color', 'INTEGER'),
          ]) {
            final info = await db.rawQuery('PRAGMA table_info($table)');
            if (info.any((row) => row['name'] == column)) continue;
            await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
          }
        }
        // Миграция на версию 4: артикул, две цены, теги и связи совместимости.
        // Все добавления идут мягко: колонки создаются только если их ещё нет,
        // поэтому существующие данные и настройки сохраняются без пересоздания БД.
        if (oldVersion < 4) {
          await _applyV4Columns(db);
        }
        // Миграция на версию 5: остатки готовых изделий, статусы оплаты
        // и наличия в заказах. Мягко: колонки только если отсутствуют,
        // старые таблицы и данные не пересоздаются и не перезаписываются.
        if (oldVersion < 5) {
          await _applyV5Columns(db);
        }
        // Миграция на версию 6: настройки интерфейса и рендеринга.
        // Настройки хранятся в app_settings, поэтому достаточно дефолтов:
        // отсутствующие ключи трактуются как значения по умолчанию,
        // старые записи и структура таблиц не меняются.
        if (oldVersion < 6) {
          await _applyV6Defaults();
        }
        // Миграция на версию 7: привязка папок к авто и множественные папки для изделий.
        if (oldVersion < 7) {
          await _applyV7Columns(db);
        }
        // Миграция на версию 8: ручная сортировка папок каталога.
        if (oldVersion < 8) {
          await _applyV8Columns(db);
        }
        // Миграция на версию 9: фотографии материалов (аддитивно).
        if (oldVersion < 9) {
          await _applyV9Columns(db);
        }
        // Миграция на версию 10: ручная сортировка материалов и готовых изделий.
        if (oldVersion < 10) {
          await _applyV10Columns(db);
        }
        // Миграция на версию 11: пункты работы/зарплаты в калькуляции изделий.
        if (oldVersion < 11) {
          await _applyV11Columns(db);
        }
        // Миграция на версию 12: кастомная иконка (фото) для папок каталога.
        if (oldVersion < 12) {
          await _applyV12Columns(db);
        }
        // Миграция на версию 13: привязки материалов к папкам каталога (аддитивно).
        if (oldVersion < 13) {
          await _applyV13Columns(db);
        }
        // Миграция на версию 14: записи календаря (новая таблица, аддитивно).
        if (oldVersion < 14) {
          await _applyV14Columns(db);
        }
        // Миграция на версию 15: гарантированное наличие всех колонок таблицы materials
        // (compat_tags, photo_names, category_id, sort_order) в существующих БД,
        // созданных до соответствующих миграций. Без потери данных.
        if (oldVersion < 15) {
          await _applyV15Columns(db);
        }
        // Миграция на версию 16: колонка sort_order в таблице order_items
        // для ручной сортировки позиций в разделе «Готово к отгрузке».
        if (oldVersion < 16) {
          await _applyV16Columns(db);
        }
      },
    );
    _db = opened;
    return opened;
  }

  /// Закрыть базу (например, перед копированием файла в бэкап).
  Future<void> close() async {
    final current = _db;
    _db = null;
    if (current != null && current.isOpen) await current.close();
  }

  /// Переоткрыть файл базы после восстановления из бэкапа.
  Future<Database> reopen() async {
    await close();
    return database;
  }

  static const List<String> _schema = [
    '''CREATE TABLE IF NOT EXISTS materials (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      unit TEXT NOT NULL,
      stock REAL NOT NULL DEFAULT 0,
      price REAL NOT NULL DEFAULT 0,
      min_threshold REAL NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      category_id TEXT,
      photo_names TEXT NOT NULL DEFAULT '',
      sort_order INTEGER NOT NULL DEFAULT 0,
      compat_tags TEXT NOT NULL DEFAULT ''
    )''',
    'CREATE INDEX IF NOT EXISTS idx_materials_name ON materials(name)',
    '''CREATE TABLE IF NOT EXISTS products (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      description TEXT NOT NULL DEFAULT '',
      sale_price REAL NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      category_id TEXT,
      sort_order INTEGER NOT NULL DEFAULT 0,
      article TEXT NOT NULL DEFAULT '',
      regular_price REAL,
      wholesale_price REAL,
      compat_tags TEXT NOT NULL DEFAULT '',
      stock REAL NOT NULL DEFAULT 0,
      min_stock REAL NOT NULL DEFAULT 0,
      compat_category_ids TEXT NOT NULL DEFAULT ''
    )''',
    '''CREATE TABLE IF NOT EXISTS components (
      id TEXT PRIMARY KEY,
      product_id TEXT NOT NULL,
      material_id TEXT NOT NULL,
      material_name TEXT NOT NULL DEFAULT '',
      unit TEXT NOT NULL DEFAULT '',
      quantity REAL NOT NULL DEFAULT 0,
      price REAL NOT NULL DEFAULT 0,
      sort_order INTEGER NOT NULL DEFAULT 0,
      FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE CASCADE
    )''',
    'CREATE INDEX IF NOT EXISTS idx_components_product ON components(product_id)',
    '''CREATE TABLE IF NOT EXISTS photos (
      id TEXT PRIMARY KEY,
      product_id TEXT NOT NULL,
      file_name TEXT NOT NULL,
      sort_order INTEGER NOT NULL DEFAULT 0,
      FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE CASCADE
    )''',
    'CREATE INDEX IF NOT EXISTS idx_photos_product ON photos(product_id)',
    '''CREATE TABLE IF NOT EXISTS work_items (
      id TEXT PRIMARY KEY,
      product_id TEXT NOT NULL,
      name TEXT NOT NULL,
      amount REAL NOT NULL DEFAULT 0,
      sort_order INTEGER NOT NULL DEFAULT 0,
      FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE CASCADE
    )''',
    'CREATE INDEX IF NOT EXISTS idx_work_items_product ON work_items(product_id)',
    '''CREATE TABLE IF NOT EXISTS production_records (
      id TEXT PRIMARY KEY,
      product_id TEXT NOT NULL DEFAULT '',
      product_name TEXT NOT NULL,
      quantity INTEGER NOT NULL DEFAULT 1,
      cost REAL NOT NULL DEFAULT 0,
      sale_price REAL NOT NULL DEFAULT 0,
      profit REAL NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL
    )''',
    'CREATE INDEX IF NOT EXISTS idx_records_date ON production_records(created_at)',
    '''CREATE TABLE IF NOT EXISTS production_consumption (
      id TEXT PRIMARY KEY,
      record_id TEXT NOT NULL,
      material_id TEXT NOT NULL DEFAULT '',
      material_name TEXT NOT NULL,
      quantity REAL NOT NULL DEFAULT 0,
      unit TEXT NOT NULL DEFAULT '',
      price REAL NOT NULL DEFAULT 0,
      amount REAL NOT NULL DEFAULT 0,
      FOREIGN KEY (record_id) REFERENCES production_records(id) ON DELETE CASCADE
    )''',
    'CREATE INDEX IF NOT EXISTS idx_consumption_record ON production_consumption(record_id)',
    '''CREATE TABLE IF NOT EXISTS app_settings (
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL
    )''',
  ];

  /// Дополнительные таблицы для версии 2.
  /// ВНИМАНИЕ: Создаём таблицы сразу со всеми колонками до v13,
  /// чтобы onCreate не требовал ALTER TABLE (ассетная БД уже имеет v13).
  static const List<String> _schemaV2 = [
    '''CREATE TABLE IF NOT EXISTS material_categories (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      created_at INTEGER NOT NULL
    )''',
    'CREATE INDEX IF NOT EXISTS idx_material_categories_name ON material_categories(name)',
    '''CREATE TABLE IF NOT EXISTS product_categories (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      parent_id TEXT,
      level INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL,
      icon TEXT DEFAULT 'folder',
      color INTEGER,
      make TEXT,
      model TEXT,
      sort_order INTEGER NOT NULL DEFAULT 0,
      photo TEXT,
      FOREIGN KEY (parent_id) REFERENCES product_categories(id) ON DELETE CASCADE
    )''',
    'CREATE INDEX IF NOT EXISTS idx_product_categories_parent ON product_categories(parent_id)',
    'CREATE INDEX IF NOT EXISTS idx_product_categories_level ON product_categories(level)',
    '''CREATE TABLE IF NOT EXISTS order_items (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      product_id TEXT,
      quantity INTEGER NOT NULL DEFAULT 1,
      note TEXT NOT NULL DEFAULT '',
      is_paid INTEGER NOT NULL DEFAULT 0,
      is_shipping INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL,
      pay_status TEXT NOT NULL DEFAULT 'unpaid',
      avail_status TEXT NOT NULL DEFAULT 'in_stock',
      material_id TEXT
    )''',
    'CREATE INDEX IF NOT EXISTS idx_order_items_shipping ON order_items(is_shipping)',
    'CREATE INDEX IF NOT EXISTS idx_order_items_created ON order_items(created_at)',
  ];

  /// Миграция версии 3: иконка и цвет папок каталога.
  /// Колонки уже включены в CREATE TABLE (_schemaV2), поэтому этот список пуст.
  /// Оставлен для совместимости с onUpgrade старых БД.
  static const List<String> _schemaV3 = const [];

  /// Новые колонки версии 4 (добавляются только при отсутствии).
  static const List<(String, String, String)> _v4Columns = [
    ('products', 'article', "TEXT NOT NULL DEFAULT ''"),
    ('products', 'regular_price', 'REAL'),
    ('products', 'wholesale_price', 'REAL'),
    ('products', 'compat_tags', "TEXT NOT NULL DEFAULT ''"),
    ('materials', 'compat_tags', "TEXT NOT NULL DEFAULT ''"),
  ];

  /// Мягкая миграция: CREATE IF NOT EXISTS + проверка colum через PRAGMA.
  Future<void> _applyV4Columns(Database db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS product_links (
      product_id TEXT NOT NULL,
      linked_product_id TEXT NOT NULL,
      link_type TEXT NOT NULL,
      PRIMARY KEY (product_id, linked_product_id, link_type)
    )''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_product_links_linked '
      'ON product_links(linked_product_id)',
    );
    for (final (table, column, definition) in _v4Columns) {
      final info = await db.rawQuery('PRAGMA table_info($table)');
      if (info.any((row) => row['name'] == column)) continue;
      await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    }
  }

  /// Новые колонки версии 5 (добавляются только при отсутствии).
  static const List<(String, String, String)> _v5Columns = [
    ('products', 'stock', 'REAL NOT NULL DEFAULT 0'),
    ('products', 'min_stock', 'REAL NOT NULL DEFAULT 0'),
    ('order_items', 'pay_status', "TEXT NOT NULL DEFAULT 'unpaid'"),
    ('order_items', 'avail_status', "TEXT NOT NULL DEFAULT 'in_stock'"),
    ('order_items', 'material_id', 'TEXT'),
  ];

  /// Мягкая миграция v5 без потери данных:
  /// - добавляет недостающие колонки со значениями по умолчанию;
  /// - переносит все позиции заказов в «Готово к отгрузке» (раздел
  ///   «В заказе» удалён из интерфейса, данные при этом сохраняются);
  /// - заполняет pay_status из прежнего флага is_paid.
  Future<void> _applyV5Columns(Database db) async {
    for (final (table, column, definition) in _v5Columns) {
      final info = await db.rawQuery('PRAGMA table_info($table)');
      if (info.any((row) => row['name'] == column)) continue;
      await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    }
    await db.execute(
      "UPDATE order_items SET pay_status = 'paid' "
      "WHERE is_paid = 1 AND (pay_status IS NULL OR pay_status = 'unpaid')",
    );
    await db.execute('UPDATE order_items SET is_shipping = 1');
  }

  // ---------------------------------------------------------------- категории материалов
  Future<List<MaterialCategory>> getMaterialCategories() async {
    final rows = await (await database).query(
      'material_categories',
      orderBy: 'name COLLATE NOCASE ASC',
    );
    return rows.map(MaterialCategory.fromMap).toList(growable: false);
  }

  Future<MaterialCategory?> getMaterialCategory(String id) async {
    final rows = await (await database).query(
      'material_categories',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return MaterialCategory.fromMap(rows.first);
  }

  Future<void> insertMaterialCategory(MaterialCategory item) async {
    await (await database).insert('material_categories', item.toMap());
  }

  Future<void> updateMaterialCategory(MaterialCategory item) async {
    await (await database).update(
      'material_categories',
      item.toMap(),
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<void> deleteMaterialCategory(String id) async {
    // При удалении категории материалы не удаляются — просто обнуляем ссылку.
    await (await database).update(
      'materials',
      {'category_id': null},
      where: 'category_id = ?',
      whereArgs: [id],
    );
    await (await database).delete(
      'material_categories',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ---------------------------------------------------------------- категории каталога (дерево)
  Future<List<ProductCategory>> getProductCategories() async {
    final rows = await (await database).query(
      'product_categories',
      orderBy: "level ASC, sort_order ASC, name COLLATE NOCASE ASC",
    );
    return rows.map(ProductCategory.fromMap).toList(growable: false);
  }

  /// Категории указанного уровня (0 = корень, 1 = подкатегория, 2 = под-подкатегория).
  Future<List<ProductCategory>> getProductCategoriesByLevel(int level) async {
    final rows = await (await database).query(
      'product_categories',
      where: 'level = ?',
      whereArgs: [level],
      orderBy: 'sort_order ASC, name COLLATE NOCASE ASC',
    );
    return rows.map(ProductCategory.fromMap).toList(growable: false);
  }

  /// Подкатегории указанного родителя.
  Future<List<ProductCategory>> getProductSubcategories(String parentId) async {
    final rows = await (await database).query(
      'product_categories',
      where: 'parent_id = ?',
      whereArgs: [parentId],
      orderBy: 'sort_order ASC, name COLLATE NOCASE ASC',
    );
    return rows.map(ProductCategory.fromMap).toList(growable: false);
  }

  Future<ProductCategory?> getProductCategory(String id) async {
    final rows = await (await database).query(
      'product_categories',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ProductCategory.fromMap(rows.first);
  }

  Future<void> insertProductCategory(ProductCategory item) async {
    await (await database).insert('product_categories', item.toMap());
  }

  Future<void> updateProductCategory(ProductCategory item) async {
    await (await database).update(
      'product_categories',
      item.toMap(),
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<void> deleteProductCategory(String id) async {
    // Удаляем папку и все дочерние (внешний ключ с ON DELETE CASCADE).
    // Ссылки из продуктов на удалённую папку и её потомков обнуляем.
    final db = await database;
    final all = await getProductCategories();
    final subtreeIds = <String>{id};
    var grew = true;
    while (grew) {
      grew = false;
      for (final c in all) {
        if (c.parentId != null &&
            subtreeIds.contains(c.parentId) &&
            !subtreeIds.contains(c.id)) {
          subtreeIds.add(c.id);
          grew = true;
        }
      }
    }
    for (final subId in subtreeIds) {
      await db.update(
        'products',
        {'category_id': null},
        where: 'category_id = ?',
        whereArgs: [subId],
      );
      await db.delete(
        'product_category_links',
        where: 'category_id = ?',
        whereArgs: [subId],
      );
      // Чистим CSV compat_category_ids у продуктов.
      final rows = await db.query(
        'products',
        columns: ['id', 'compat_category_ids'],
        where: "compat_category_ids LIKE ?",
        whereArgs: ['%$subId%'],
      );
      for (final row in rows) {
        final raw = (row['compat_category_ids'] as String?) ?? '';
        final ids = raw
            .split(',')
            .where((s) => s.isNotEmpty && s != subId)
            .toList();
        await db.update(
          'products',
          {'compat_category_ids': ids.join(',')},
          where: 'id = ?',
          whereArgs: [row['id']],
        );
      }
    }
    for (final subId in subtreeIds) {
      await db.delete(
        'material_folder_links',
        where: 'category_id = ?',
        whereArgs: [subId],
      );
    }
    await db.delete('product_categories', where: 'id = ?', whereArgs: [id]);
  }

  // ---------------------------------------------------------------- материалы
  Future<List<MaterialItem>> getMaterials({String? categoryId}) async {
    final db = await database;
    const orderBy = 'sort_order ASC, name COLLATE NOCASE ASC';
    if (categoryId == null) {
      final rows = await db.query('materials', orderBy: orderBy);
      return rows.map(MaterialItem.fromMap).toList(growable: false);
    }
    final rows = await db.query(
      'materials',
      where: 'category_id = ?',
      whereArgs: [categoryId],
      orderBy: orderBy,
    );
    return rows.map(MaterialItem.fromMap).toList(growable: false);
  }

  Future<MaterialItem?> getMaterial(String id) async {
    final rows = await (await database).query(
      'materials',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return MaterialItem.fromMap(rows.first);
  }

  Future<void> insertMaterial(MaterialItem item) async {
    await (await database).insert('materials', item.toMap());
  }

  Future<void> updateMaterial(MaterialItem item) async {
    await (await database).update(
      'materials',
      item.toMap(),
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<void> deleteMaterial(String id) async {
    await (await database).delete(
      'materials',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Изменение остатка на delta (плюс или минус).
  Future<void> adjustStock(String id, double delta) async {
    await (await database).rawUpdate(
      'UPDATE materials SET stock = stock + ?, updated_at = ? WHERE id = ?',
      [delta, DateTime.now().millisecondsSinceEpoch, id],
    );
  }

  Future<int> countComponentsForMaterial(String materialId) async {
    final result = await (await database).query(
      'components',
      columns: ['COUNT(DISTINCT product_id) AS c'],
      where: 'material_id = ?',
      whereArgs: [materialId],
    );
    return (result.first['c'] as num?)?.toInt() ?? 0;
  }

  // ---------------------------------------------------------------- изделия
  Future<List<Product>> getProducts({String? categoryId}) async {
    final db = await database;
    final materialMap = {for (final m in await getMaterials()) m.id: m};
    const productOrderBy = 'sort_order ASC, name COLLATE NOCASE ASC';
    final productRows = categoryId == null
        ? await db.query('products', orderBy: productOrderBy)
        : await db.query(
            'products',
            where: 'category_id = ?',
            whereArgs: [categoryId],
            orderBy: productOrderBy,
          );
    final componentRows = await db.query(
      'components',
      orderBy: 'sort_order ASC',
    );
    final photoRows = await db.query('photos', orderBy: 'sort_order ASC');
    final workItemRows = await db.query(
      'work_items',
      orderBy: 'sort_order ASC',
    );

    final componentsByProduct = <String, List<ProductComponent>>{};
    for (final row in componentRows) {
      final c = ProductComponent.fromMap(row);
      final material = materialMap[c.materialId];
      final actual = material == null
          ? c
          : c.copyWith(
              price: material.price,
              materialName: material.name,
              unit: material.unit,
            );
      (componentsByProduct[row['product_id'] as String] ??= []).add(actual);
    }

    final photosByProduct = <String, List<String>>{};
    for (final row in photoRows) {
      (photosByProduct[row['product_id'] as String] ??= []).add(
        row['file_name'] as String,
      );
    }

    final workItemsByProduct = <String, List<ProductWorkItem>>{};
    for (final row in workItemRows) {
      (workItemsByProduct[row['product_id'] as String] ??= []).add(
        ProductWorkItem.fromMap(row),
      );
    }

    final products = productRows
        .map((row) {
          final id = row['id'] as String;
          return Product(
            id: id,
            name: row['name'] as String,
            description: (row['description'] as String?) ?? '',
            salePrice: (row['sale_price'] as num?)?.toDouble() ?? 0,
            photos: photosByProduct[id] ?? const [],
            components: componentsByProduct[id] ?? const [],
            createdAt: DateTime.fromMillisecondsSinceEpoch(
              (row['created_at'] as num?)?.toInt() ?? 0,
            ),
            updatedAt: DateTime.fromMillisecondsSinceEpoch(
              (row['updated_at'] as num?)?.toInt() ?? 0,
            ),
            categoryId: row['category_id'] as String?,
            article: (row['article'] as String?) ?? '',
            regularPrice: (row['regular_price'] as num?)?.toDouble(),
            wholesalePrice: (row['wholesale_price'] as num?)?.toDouble(),
            compatibilityTags: (row['compat_tags'] as String?) ?? '',
            stock: (row['stock'] as num?)?.toDouble() ?? 0,
            minStock: (row['min_stock'] as num?)?.toDouble() ?? 0,
            compatibleCategoryIds: (row['compat_category_ids'] as String? ?? '')
                .split(',')
                .where((s) => s.isNotEmpty)
                .toList(),
            sortOrder: (row['sort_order'] as num?)?.toInt() ?? 0,
            workItems: workItemsByProduct[id] ?? const [],
          );
        })
        .toList(growable: false);

    await _attachProductLinks(db, products);
    return products;
  }

  /// Двусторонние связи «деталь — двигатель» и «двигатель — совместимая деталь».
  Future<void> _attachProductLinks(Database db, List<Product> products) async {
    final rows = await db.query('product_links');
    final engines = <String, List<String>>{};
    final compatibles = <String, List<String>>{};
    for (final row in rows) {
      final id = row['product_id'] as String;
      final linked = row['linked_product_id'] as String;
      if (row['link_type'] == 'engine') {
        (engines[id] ??= []).add(linked);
      } else if (row['link_type'] == 'compatible') {
        (compatibles[id] ??= []).add(linked);
      }
    }
    for (var i = 0; i < products.length; i++) {
      final p = products[i];
      products[i] = p.copyWith(
        engineIds: engines[p.id] ?? const [],
        compatibleProductIds: compatibles[p.id] ?? const [],
      );
    }
  }

  Future<Product?> getProduct(String id) async {
    final products = await getProducts();
    for (final product in products) {
      if (product.id == id) return product;
    }
    return null;
  }

  /// Полная замена изделия вместе с компонентами и списком фото.
  Future<void> saveProduct(Product product) async {
    final db = await database;
    await db.transaction((tx) async {
      final existing = await tx.query(
        'products',
        where: 'id = ?',
        whereArgs: [product.id],
        limit: 1,
      );
      if (existing.isEmpty) {
        await tx.insert('products', product.toMap());
      } else {
        await tx.update(
          'products',
          product.toMap(),
          where: 'id = ?',
          whereArgs: [product.id],
        );
      }
      await tx.delete(
        'components',
        where: 'product_id = ?',
        whereArgs: [product.id],
      );
      for (var i = 0; i < product.components.length; i++) {
        await tx.insert(
          'components',
          product.components[i].toMap(productId: product.id, order: i),
        );
      }
      await tx.delete(
        'photos',
        where: 'product_id = ?',
        whereArgs: [product.id],
      );
      for (var i = 0; i < product.photos.length; i++) {
        await tx.insert('photos', {
          'id': newId(),
          'product_id': product.id,
          'file_name': product.photos[i],
          'sort_order': i,
        });
      }
      await _writeProductLinks(tx, product);
      await _writeProductCategoryLinks(tx, product);
      await _writeProductWorkItems(tx, product);
    });
  }

  /// Сохраняет пункты работы/зарплаты изделия.
  Future<void> _writeProductWorkItems(Transaction tx, Product product) async {
    await tx.delete(
      'work_items',
      where: 'product_id = ?',
      whereArgs: [product.id],
    );
    for (var i = 0; i < product.workItems.length; i++) {
      await tx.insert(
        'work_items',
        product.workItems[i].toMap(productId: product.id, order: i),
      );
    }
  }

  /// Перезаписывает связи изделия с папками каталога (многие-ко-многим).
  Future<void> _writeProductCategoryLinks(
    Transaction tx,
    Product product,
  ) async {
    final id = product.id;
    await tx.delete(
      'product_category_links',
      where: 'product_id = ?',
      whereArgs: [id],
    );
    for (final catId in product.compatibleCategoryIds) {
      await tx.insert('product_category_links', {
        'product_id': id,
        'category_id': catId,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  /// Перезаписывает симметричные связи: деталь ↔ двигатель.
  Future<void> _writeProductLinks(Transaction tx, Product product) async {
    final id = product.id;
    await tx.delete(
      'product_links',
      where: 'product_id = ? OR linked_product_id = ?',
      whereArgs: [id, id],
    );
    Future<void> put(String other, String type) async {
      if (other == id) return;
      await tx.insert('product_links', {
        'product_id': id,
        'linked_product_id': other,
        'link_type': type,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      final reverse = type == 'engine' ? 'compatible' : 'engine';
      await tx.insert('product_links', {
        'product_id': other,
        'linked_product_id': id,
        'link_type': reverse,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }

    for (final engineId in product.engineIds) {
      await put(engineId, 'engine');
    }
    for (final detailId in product.compatibleProductIds) {
      await put(detailId, 'compatible');
    }
  }

  Future<void> deleteProduct(String id) async {
    final db = await database;
    await db.transaction((tx) async {
      await tx.delete(
        'product_links',
        where: 'product_id = ? OR linked_product_id = ?',
        whereArgs: [id, id],
      );
      await tx.delete('work_items', where: 'product_id = ?', whereArgs: [id]);
      await tx.delete('products', where: 'id = ?', whereArgs: [id]);
    });
  }

  // ---------------------------------------------------------------- история
  Future<List<ProductionRecord>> getRecords() async {
    final db = await database;
    final recordRows = await db.query(
      'production_records',
      orderBy: 'created_at DESC',
    );
    final consumptionRows = await db.query('production_consumption');

    final byRecord = <String, List<ConsumptionItem>>{};
    for (final row in consumptionRows) {
      (byRecord[row['record_id'] as String] ??= []).add(
        ConsumptionItem.fromMap(row),
      );
    }
    return recordRows
        .map(
          (row) => ProductionRecord.fromMap(
            row,
            byRecord[row['id'] as String] ?? const [],
          ),
        )
        .toList(growable: false);
  }

  /// Производство: списывает материалы, пишет историю, возвращает остатки ниже порога.
  Future<ProductionResult> produce(Product product, int quantity) async {
    final db = await database;
    late final ProductionRecord record;
    final lowNames = <String>{};

    await db.transaction((tx) async {
      final materialRows = await tx.query('materials');
      final byId = <String, MaterialItem>{};
      for (final row in materialRows) {
        final material = MaterialItem.fromMap(row);
        byId[material.id] = material;
      }

      final items = <ConsumptionItem>[];
      final deductionByMaterial = <String, double>{};
      var cost = 0.0;
      for (final component in product.components) {
        final material = byId[component.materialId];
        final price = material?.price ?? component.price;
        final used = component.quantity * quantity;
        final amount = used * price;
        cost += amount;
        items.add(
          ConsumptionItem(
            id: newId(),
            materialId: component.materialId,
            materialName: material?.name ?? component.materialName,
            quantity: used,
            unit: material?.unit ?? component.unit,
            price: price,
            amount: amount,
          ),
        );
        if (material != null) {
          deductionByMaterial[material.id] =
              (deductionByMaterial[material.id] ?? 0) + used;
        }
      }

      // Один материал может встречаться в нескольких компонентах — списываем суммарно.
      for (final entry in deductionByMaterial.entries) {
        final material = byId[entry.key]!;
        final newStock = material.stock - entry.value;
        await tx.update(
          'materials',
          {
            'stock': newStock,
            'updated_at': DateTime.now().millisecondsSinceEpoch,
          },
          where: 'id = ?',
          whereArgs: [material.id],
        );
        if (newStock <= material.minThreshold) lowNames.add(material.name);
      }

      // Производство пополняет готовый запас изделия.
      await tx.rawUpdate('UPDATE products SET stock = stock + ? WHERE id = ?', [
        quantity.toDouble(),
        product.id,
      ]);

      final sale = product.salePrice * quantity;
      record = ProductionRecord(
        id: newId(),
        productId: product.id,
        productName: product.name,
        quantity: quantity,
        cost: cost,
        salePrice: sale,
        profit: sale - cost,
        createdAt: DateTime.now(),
        items: items,
      );
      await tx.insert('production_records', record.toMap());
      for (final item in items) {
        await tx.insert(
          'production_consumption',
          item.toMap(recordId: record.id),
        );
      }
    });

    return ProductionResult(record: record, lowStockNames: lowNames.toList());
  }

  // ---------------------------------------------------------------- заказы (В заказе / На отправку)
  Future<List<OrderItem>> getOrderItems({bool? isShipping}) async {
    final db = await database;
    if (isShipping == null) {
      final rows = await db.query(
        'order_items',
        orderBy: 'sort_order ASC, created_at DESC',
      );
      return rows.map(OrderItem.fromMap).toList(growable: false);
    }
    final rows = await db.query(
      'order_items',
      where: 'is_shipping = ?',
      whereArgs: [isShipping ? 1 : 0],
      orderBy: 'sort_order ASC, created_at DESC',
    );
    return rows.map(OrderItem.fromMap).toList(growable: false);
  }

  Future<OrderItem?> getOrderItem(String id) async {
    final rows = await (await database).query(
      'order_items',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return OrderItem.fromMap(rows.first);
  }

  Future<void> insertOrderItem(OrderItem item) async {
    await (await database).insert('order_items', item.toMap());
  }

  Future<void> updateOrderItem(OrderItem item) async {
    await (await database).update(
      'order_items',
      item.toMap(),
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<void> deleteOrderItem(String id) async {
    await (await database).delete(
      'order_items',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Переместить позицию между разделами «В заказе» и «На отправку».
  Future<void> moveOrderItem(String id, bool isShipping) async {
    await (await database).update(
      'order_items',
      {'is_shipping': isShipping ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ---------------------------------------------------------------- настройки
  Future<AppSettings> getSettings() async {
    final rows = await (await database).query('app_settings');
    final values = {
      for (final row in rows) row['key'] as String: row['value'] as String,
    };
    final kind = RingtoneKind.values.firstWhere(
      (k) => k.name == values['ringtone'],
      orElse: () => RingtoneKind.alarm,
    );
    return AppSettings(
      ringtone: kind,
      soundFile: values['sound_file'],
      themeIndex: (values['theme_index'] == null)
          ? 0
          : int.tryParse(values['theme_index']!) ?? 0,
      themeMode: int.tryParse(values['theme_mode'] ?? '') ?? 2,
      accentColor: values['accent_color'] == null
          ? null
          : int.tryParse(values['accent_color']!),
      iconStyle: int.tryParse(values['icon_style'] ?? '') ?? 0,
      autoFillCompatibility: values['auto_fill_compatibility'] == null
          ? true
          : values['auto_fill_compatibility'] == '1',
      gradientDirection: int.tryParse(values['gradient_direction'] ?? '') ?? 2,
      gradientStartColor: values['gradient_start'] == null
          ? null
          : int.tryParse(values['gradient_start']!),
      gradientEndColor: values['gradient_end'] == null
          ? null
          : int.tryParse(values['gradient_end']!),
      gradientMidColor: values['gradient_mid'] == null
          ? null
          : int.tryParse(values['gradient_mid']!),
      backgroundGradientKind:
          int.tryParse(values['gradient_kind'] ?? '') ?? 0,
      backgroundGradientColorCount:
          int.tryParse(values['gradient_colors'] ?? '') ?? 2,
      catalogViewMode: int.tryParse(values['catalog_view'] ?? '') ?? 0,
      orderPickerSort: int.tryParse(values['order_picker_sort'] ?? '') ?? 0,
      historyAutoRefresh: values['history_auto'] == null
          ? true
          : values['history_auto'] == '1',
      strictMode: values['strict_mode'] == '1',
      glassEffect: values['glass_effect'] == null
          ? true
          : values['glass_effect'] == '1',
      shadow3d: values['shadow_3d'] == null ? true : values['shadow_3d'] == '1',
      specularHighlights: values['specular'] == null
          ? true
          : values['specular'] == '1',
      tileShape: int.tryParse(values['tile_shape'] ?? '') ?? 0,
      iconPreset: int.tryParse(values['icon_preset'] ?? '') ?? 0,
      backgroundGradient: values['background_gradient'] == '1',
      surfaceColor: values['surface_color'] == null
          ? null
          : int.tryParse(values['surface_color']!),
      buttonColor: values['button_color'] == null
          ? null
          : int.tryParse(values['button_color']!),
      textColor: values['text_color'] == null
          ? null
          : int.tryParse(values['text_color']!),
      textSecondaryColor: values['text_secondary_color'] == null
          ? null
          : int.tryParse(values['text_secondary_color']!),
      cardGradientEnabled: values['card_gradient'] == '1',
      cardGradientStartColor: values['card_gradient_start'] == null
          ? null
          : int.tryParse(values['card_gradient_start']!),
      cardGradientEndColor: values['card_gradient_end'] == null
          ? null
          : int.tryParse(values['card_gradient_end']!),
      cardBorderColor: values['card_border'] == null
          ? null
          : int.tryParse(values['card_border']!),
      cardOpacity: double.tryParse(values['card_opacity'] ?? '') ?? 1.0,
      cardShadowIntensity:
          double.tryParse(values['card_shadow'] ?? '') ?? 0.0,
      snowEnabled: values['snow_enabled'] == '1',
      snowCount: double.tryParse(values['snow_count'] ?? '') ?? 60,
      snowSize: double.tryParse(values['snow_size'] ?? '') ?? 4.0,
      snowSpeed: double.tryParse(values['snow_speed'] ?? '') ?? 0.7,
      snowOpacity: double.tryParse(values['snow_opacity'] ?? '') ?? 0.7,
    );
  }

  Future<void> saveSettings(AppSettings settings) async {
    final db = await database;
    await db.insert('app_settings', {
      'key': 'ringtone',
      'value': settings.ringtone.name,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    if (settings.soundFile == null) {
      await db.delete(
        'app_settings',
        where: 'key = ?',
        whereArgs: ['sound_file'],
      );
    } else {
      await db.insert('app_settings', {
        'key': 'sound_file',
        'value': settings.soundFile!,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await db.insert('app_settings', {
      'key': 'theme_index',
      'value': settings.themeIndex.toString(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await db.insert('app_settings', {
      'key': 'theme_mode',
      'value': settings.themeMode.toString(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    if (settings.accentColor == null) {
      await db.delete(
        'app_settings',
        where: 'key = ?',
        whereArgs: ['accent_color'],
      );
    } else {
      await db.insert('app_settings', {
        'key': 'accent_color',
        'value': settings.accentColor.toString(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await db.insert('app_settings', {
      'key': 'icon_style',
      'value': settings.iconStyle.toString(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await db.insert('app_settings', {
      'key': 'auto_fill_compatibility',
      'value': settings.autoFillCompatibility ? '1' : '0',
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await db.insert('app_settings', {
      'key': 'gradient_direction',
      'value': settings.gradientDirection.toString(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    if (settings.gradientStartColor == null) {
      await db.delete(
        'app_settings',
        where: 'key = ?',
        whereArgs: ['gradient_start'],
      );
    } else {
      await db.insert('app_settings', {
        'key': 'gradient_start',
        'value': settings.gradientStartColor.toString(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    if (settings.gradientEndColor == null) {
      await db.delete(
        'app_settings',
        where: 'key = ?',
        whereArgs: ['gradient_end'],
      );
    } else {
      await db.insert('app_settings', {
        'key': 'gradient_end',
        'value': settings.gradientEndColor.toString(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await db.insert('app_settings', {
      'key': 'catalog_view',
      'value': settings.catalogViewMode.toString(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await db.insert('app_settings', {
      'key': 'order_picker_sort',
      'value': settings.orderPickerSort.toString(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await db.insert('app_settings', {
      'key': 'history_auto',
      'value': settings.historyAutoRefresh ? '1' : '0',
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await _saveFxSettings(db, settings);
        await _saveBackgroundSettings(db, settings);
    await db.insert('app_settings', {'key': 'snow_enabled', 'value': settings.snowEnabled ? '1' : '0'}, conflictAlgorithm: ConflictAlgorithm.replace);
    await db.insert('app_settings', {'key': 'snow_count', 'value': settings.snowCount.toString()}, conflictAlgorithm: ConflictAlgorithm.replace);
    await db.insert('app_settings', {'key': 'snow_size', 'value': settings.snowSize.toString()}, conflictAlgorithm: ConflictAlgorithm.replace);
    await db.insert('app_settings', {'key': 'snow_speed', 'value': settings.snowSpeed.toString()}, conflictAlgorithm: ConflictAlgorithm.replace);
    await db.insert('app_settings', {'key': 'snow_opacity', 'value': settings.snowOpacity.toString()}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Запись/удаление настроек фона.
  Future<void> _saveBackgroundSettings(
    Database db,
    AppSettings settings,
  ) async {
    Future<void> set(String key, String value) => db.insert('app_settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);

    Future<void> remove(String key) =>
        db.delete('app_settings', where: 'key = ?', whereArgs: [key]);

    if (settings.backgroundGradient) {
      await set('background_gradient', '1');
    } else {
      await remove('background_gradient');
    }
    if (settings.surfaceColor == null) {
      await remove('surface_color');
    } else {
      await set('surface_color', settings.surfaceColor!.toString());
    }
    if (settings.buttonColor == null) {
      await remove('button_color');
    } else {
      await set('button_color', settings.buttonColor!.toString());
    }
    if (settings.textColor == null) {
      await remove('text_color');
    } else {
      await set('text_color', settings.textColor!.toString());
    }
    if (settings.textSecondaryColor == null) {
      await remove('text_secondary_color');
    } else {
      await set(
        'text_secondary_color',
        settings.textSecondaryColor!.toString(),
      );
    }
    if (settings.gradientMidColor == null) {
      await remove('gradient_mid');
    } else {
      await set('gradient_mid', settings.gradientMidColor!.toString());
    }
    await set('gradient_kind', settings.backgroundGradientKind.toString());
    await set(
      'gradient_colors',
      settings.backgroundGradientColorCount.toString(),
    );
    if (settings.cardGradientEnabled) {
      await set('card_gradient', '1');
    } else {
      await remove('card_gradient');
    }
    if (settings.cardGradientStartColor == null) {
      await remove('card_gradient_start');
    } else {
      await set(
        'card_gradient_start',
        settings.cardGradientStartColor!.toString(),
      );
    }
    if (settings.cardGradientEndColor == null) {
      await remove('card_gradient_end');
    } else {
      await set(
        'card_gradient_end',
        settings.cardGradientEndColor!.toString(),
      );
    }
    if (settings.cardBorderColor == null) {
      await remove('card_border');
    } else {
      await set('card_border', settings.cardBorderColor!.toString());
    }
    await set('card_opacity', settings.cardOpacity.toString());
    await set('card_shadow', settings.cardShadowIntensity.toString());
  }

  /// Запись/удаление настроек интерфейса и рендеринга.
  Future<void> _saveFxSettings(Database db, AppSettings settings) async {
    Future<void> set(String key, String value) => db.insert('app_settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);

    Future<void> remove(String key) =>
        db.delete('app_settings', where: 'key = ?', whereArgs: [key]);

    if (settings.strictMode) {
      await remove('strict_mode');
    } else {
      await set('strict_mode', settings.strictMode ? '1' : '0');
    }
    if (settings.glassEffect) {
      await remove('glass_effect');
    } else {
      await set('glass_effect', settings.glassEffect ? '1' : '0');
    }
    if (settings.shadow3d) {
      await remove('shadow_3d');
    } else {
      await set('shadow_3d', settings.shadow3d ? '1' : '0');
    }
    if (settings.specularHighlights) {
      await remove('specular');
    } else {
      await set('specular', settings.specularHighlights ? '1' : '0');
    }
    if (settings.tileShape == 0) {
      await remove('tile_shape');
    } else {
      await set('tile_shape', settings.tileShape.toString());
    }
    if (settings.iconPreset == 0) {
      await remove('icon_preset');
    } else {
      await set('icon_preset', settings.iconPreset.toString());
    }
  }

  /// Мягкая миграция v6: значения по умолчанию для новых настроек.
  /// Дефолты не записываются — они применяются при чтении отсутствующих ключей,
  /// поэтому существующие данные и таблицы не затрагиваются.
  Future<void> _applyV6Defaults() async {}

  /// Новые колонки и таблицы версии 7 (добавляются только при отсутствии).
  static const List<(String, String, String)> _v7Columns = [
    ('product_categories', 'make', 'TEXT'),
    ('product_categories', 'model', 'TEXT'),
    ('products', 'compat_category_ids', "TEXT NOT NULL DEFAULT ''"),
  ];

  static const List<(String, String, String)> _v8Columns = [
    ('product_categories', 'sort_order', 'INTEGER NOT NULL DEFAULT 0'),
  ];

  static const List<(String, String, String)> _v9Columns = [
    ('materials', 'photo_names', "TEXT NOT NULL DEFAULT ''"),
  ];

  static const List<(String, String, String)> _v10Columns = [
    ('materials', 'sort_order', 'INTEGER NOT NULL DEFAULT 0'),
    ('products', 'sort_order', 'INTEGER NOT NULL DEFAULT 0'),
  ];

  /// Мягкая миграция v11: таблица пунктов работы/зарплаты (work_items).
  /// Создаёт таблицу, если её нет (в старых бэкапах с версией < 11 её нет).
  Future<void> _applyV11Columns(Database db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS work_items (
      id TEXT PRIMARY KEY,
      product_id TEXT NOT NULL,
      name TEXT NOT NULL,
      amount REAL NOT NULL DEFAULT 0,
      sort_order INTEGER NOT NULL DEFAULT 0,
      FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE CASCADE
    )''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_work_items_product ON work_items(product_id)',
    );
  }

  /// Мягкая миграция v12: кастомная иконка (фото) для папок каталога.
  /// Добавляет колонку photo в product_categories, если её нет.
  Future<void> _applyV12Columns(Database db) async {
    final info = await db.rawQuery('PRAGMA table_info(product_categories)');
    if (info.any((row) => row['name'] == 'photo')) return;
    await db.execute('ALTER TABLE product_categories ADD COLUMN photo TEXT');
  }

  /// Мягкая миграция v13: таблица ссылок материалов на папки каталога.
  /// Существующие таблицы и данные не затрагиваются.
  Future<void> _applyV13Columns(Database db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS material_folder_links (
      material_id TEXT NOT NULL,
      category_id TEXT NOT NULL,
      PRIMARY KEY (material_id, category_id)
    )''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_material_folder_links_category '
      'ON material_folder_links(category_id)',
    );
  }

  /// Мягкая миграция v14: отдельная таблица записей календаря.
  /// Существующие таблицы, колонки и данные не затрагиваются;
  /// файл moy_sklad.db целиком попадает в ZIP-бэкап.
  Future<void> _applyV14Columns(Database db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS calendar_events (
      id TEXT PRIMARY KEY,
      date TEXT NOT NULL,
      time TEXT NOT NULL,
      text TEXT NOT NULL,
      remind_enabled INTEGER NOT NULL DEFAULT 1,
      remind_offset_minutes INTEGER NOT NULL DEFAULT 0,
      notification_id INTEGER,
      done INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL
    )''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_calendar_events_date ON calendar_events(date)',
    );
  }

  /// Колонки, которые гарантированно должны быть в таблице materials.
  /// Добавляются только если отсутствуют (мягкая миграция, без потери данных).
  static const List<(String, String, String)> _v15Columns = [
    ('materials', 'category_id', 'TEXT'),
    ('materials', 'compat_tags', "TEXT NOT NULL DEFAULT ''"),
    ('materials', 'photo_names', "TEXT NOT NULL DEFAULT ''"),
    ('materials', 'sort_order', 'INTEGER NOT NULL DEFAULT 0'),
  ];

  /// Мягкая миграция v15: гарантирует наличие всех колонок таблицы materials
  /// (compat_tags, photo_names, category_id, sort_order) в существующих БД,
  /// созданных до соответствующих миграций. Без потери данных.
  Future<void> _applyV15Columns(Database db) async {
    for (final (table, column, definition) in _v15Columns) {
      final info = await db.rawQuery('PRAGMA table_info($table)');
      if (info.any((row) => row['name'] == column)) continue;
      await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    }
  }

  /// Колонка sort_order в таблице order_items для ручной сортировки позиций
  /// в разделе «Готово к отгрузке». Добавляется только если отсутствует.
  static const List<(String, String, String)> _v16Columns = [
    ('order_items', 'sort_order', 'INTEGER NOT NULL DEFAULT 0'),
  ];

  /// Мягкая миграция v16: гарантирует наличие колонки sort_order в таблице
  /// order_items в существующих БД. Без потери данных.
  Future<void> _applyV16Columns(Database db) async {
    for (final (table, column, definition) in _v16Columns) {
      final info = await db.rawQuery('PRAGMA table_info($table)');
      if (info.any((row) => row['name'] == column)) continue;
      await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    }
  }

  /// Все записи календаря, упорядоченные по дате и времени.
  Future<List<CalendarEvent>> getCalendarEvents() async {
    final rows = await (await database).query(
      'calendar_events',
      orderBy: 'date ASC, time ASC',
    );
    return rows.map(CalendarEvent.fromMap).toList();
  }

  /// Создать или обновить запись календаря.
  Future<void> saveCalendarEvent(CalendarEvent event) async {
    await (await database).insert(
      'calendar_events',
      event.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Удалить запись календаря.
  Future<void> deleteCalendarEvent(String id) async {
    await (await database).delete(
      'calendar_events',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Пары (material_id, category_id) привязок материалов к папкам каталога.
  Future<Map<String, List<String>>> getMaterialFolderLinks() async {
    final rows = await (await database).query('material_folder_links');
    final result = <String, List<String>>{};
    for (final row in rows) {
      final materialId = row['material_id'] as String;
      final categoryId = row['category_id'] as String;
      (result[materialId] ??= []).add(categoryId);
    }
    return result;
  }

  /// Добавляет ссылки материалов на папку без создания дубликатов записей.
  Future<void> linkMaterialsToCategory(
    List<String> materialIds,
    String categoryId,
  ) async {
    final db = await database;
    await db.transaction((tx) async {
      for (final materialId in materialIds) {
        await tx.insert('material_folder_links', {
          'material_id': materialId,
          'category_id': categoryId,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    });
  }

  /// Убирает ссылку материала только из указанной папки.
  Future<void> unlinkMaterialFromCategory(
    String materialId,
    String categoryId,
  ) async {
    await (await database).delete(
      'material_folder_links',
      where: 'material_id = ? AND category_id = ?',
      whereArgs: [materialId, categoryId],
    );
  }

  /// Мягкая миграция v9: фотографии материалов.
  /// Колонка добавляется только при отсутствии, старые остатки/цены не меняются.
  Future<void> _applyV9Columns(Database db) async {
    for (final (table, column, definition) in _v9Columns) {
      final info = await db.rawQuery('PRAGMA table_info($table)');
      if (info.any((row) => row['name'] == column)) continue;
      await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    }
  }

  /// Мягкая миграция v10: ручная сортировка материалов и готовых изделий.
  Future<void> _applyV10Columns(Database db) async {
    for (final (table, column, definition) in _v10Columns) {
      final info = await db.rawQuery('PRAGMA table_info($table)');
      if (info.any((row) => row['name'] == column)) continue;
      await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    }

    // Бэкофилл материалов: по имени (стабильно, без потери данных).
    final matRows = await db.query(
      'materials',
      columns: ['id', 'name'],
      orderBy: "name COLLATE NOCASE ASC, created_at ASC",
    );
    for (var i = 0; i < matRows.length; i++) {
      await db.update(
        'materials',
        {'sort_order': i},
        where: 'id = ?',
        whereArgs: [matRows[i]['id']],
      );
    }

    // Бэкофилл готовых изделий: по имени (сохраняет видимый порядок).
    final prodRows = await db.query(
      'products',
      columns: ['id', 'name'],
      orderBy: "name COLLATE NOCASE ASC, created_at DESC",
    );
    for (var i = 0; i < prodRows.length; i++) {
      await db.update(
        'products',
        {'sort_order': i},
        where: 'id = ?',
        whereArgs: [prodRows[i]['id']],
      );
    }
  }

  /// Мягкая миграция v8: ручная сортировка папок каталога.
  Future<void> _applyV8Columns(Database db) async {
    for (final (table, column, definition) in _v8Columns) {
      final info = await db.rawQuery('PRAGMA table_info($table)');
      if (info.any((row) => row['name'] == column)) continue;
      await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    }
    // Бэкофилл: стабильный порядок по имени внутри каждого родителя.
    final rows = await db.query(
      'product_categories',
      columns: ['id', 'parent_id', 'name'],
      orderBy:
          "COALESCE(parent_id,'') ASC, name COLLATE NOCASE ASC, created_at ASC",
    );
    final counters = <String, int>{};
    for (final row in rows) {
      final parent = (row['parent_id'] as String?) ?? '__root__';
      final i = counters[parent] ?? 0;
      counters[parent] = i + 1;
      await db.update(
        'product_categories',
        {'sort_order': i},
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }
  }

  /// Мягкая миграция v7: привязка папок к авто и множественные папки для изделий.
  /// - Добавляет make/model в product_categories.
  /// - Добавляет compat_category_ids в products (хранится как CSV).
  /// - Создаёт таблицу product_category_links для связи许多-ко-многим.
  /// Старые данные не перезаписываются и не удаляются.
  Future<void> _applyV7Columns(Database db) async {
    for (final (table, column, definition) in _v7Columns) {
      final info = await db.rawQuery('PRAGMA table_info($table)');
      if (info.any((row) => row['name'] == column)) continue;
      await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    }
    await db.execute('''CREATE TABLE IF NOT EXISTS product_category_links (
      product_id TEXT NOT NULL,
      category_id TEXT NOT NULL,
      PRIMARY KEY (product_id, category_id),
      FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE CASCADE,
      FOREIGN KEY (category_id) REFERENCES product_categories(id) ON DELETE CASCADE
    )''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_product_category_links_category '
      'ON product_category_links(category_id)',
    );
  }

  // ---------------------------------------------------------------- готовый запас и история
  /// Изменение остатка готового изделия на delta (плюс или минус).
  Future<void> adjustProductStock(String id, double delta) async {
    await (await database).rawUpdate(
      'UPDATE products SET stock = stock + ?, updated_at = ? WHERE id = ?',
      [delta, DateTime.now().millisecondsSinceEpoch, id],
    );
  }

  /// Удаление записи истории. При [restoreStock] списанные материалы
  /// возвращаются на склад, а готовый запас изделия уменьшается на
  /// количество произведённого изделия.
  Future<void> deleteRecord(String id, {required bool restoreStock}) async {
    final db = await database;
    await db.transaction((tx) async {
      final recordRows = await tx.query(
        'production_records',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (recordRows.isEmpty) return;
      final record = ProductionRecord.fromMap(recordRows.first, const []);
      if (restoreStock) {
        final itemRows = await tx.query(
          'production_consumption',
          where: 'record_id = ?',
          whereArgs: [id],
        );
        for (final row in itemRows) {
          final item = ConsumptionItem.fromMap(row);
          if (item.materialId.isEmpty) continue;
          await tx.rawUpdate(
            'UPDATE materials SET stock = stock + ?, updated_at = ? WHERE id = ?',
            [
              item.quantity,
              DateTime.now().millisecondsSinceEpoch,
              item.materialId,
            ],
          );
        }
        if (record.productId.isNotEmpty) {
          await tx.rawUpdate(
            'UPDATE products SET stock = stock - ? WHERE id = ?',
            [record.quantity.toDouble(), record.productId],
          );
        }
      }
      await tx.delete('production_records', where: 'id = ?', whereArgs: [id]);
    });
  }
}
