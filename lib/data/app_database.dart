import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/app_settings.dart';
import '../models/material_item.dart';
import '../models/product.dart';
import '../models/production_record.dart';
import '../utils.dart';

/// Единственная точка доступа к локальной SQLite-базе «Мой склад».
class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();

  Database? _db;
  Future<String>? _cachedPath;

  static const int schemaVersion = 1;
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

  Future<Database> get database async {
    final current = _db;
    if (current != null && current.isOpen) return current;
    final opened = await openDatabase(
      await path,
      version: schemaVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        final batch = db.batch();
        for (final sql in _schema) {
          batch.execute(sql);
        }
        await batch.commit(noResult: true);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        // Пока есть только первая версия схемы.
        for (final sql in _schema) {
          await db.execute(sql);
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
      updated_at INTEGER NOT NULL
    )''',
    'CREATE INDEX IF NOT EXISTS idx_materials_name ON materials(name)',
    '''CREATE TABLE IF NOT EXISTS products (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      description TEXT NOT NULL DEFAULT '',
      sale_price REAL NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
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

  // ---------------------------------------------------------------- материалы
  Future<List<MaterialItem>> getMaterials() async {
    final rows = await (await database).query('materials', orderBy: 'name COLLATE NOCASE ASC');
    return rows.map(MaterialItem.fromMap).toList(growable: false);
  }

  Future<MaterialItem?> getMaterial(String id) async {
    final rows = await (await database).query('materials', where: 'id = ?', whereArgs: [id], limit: 1);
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
    await (await database).delete('materials', where: 'id = ?', whereArgs: [id]);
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
  Future<List<Product>> getProducts() async {
    final db = await database;
    final materialMap = {for (final m in await getMaterials()) m.id: m};
    final productRows = await db.query('products', orderBy: 'created_at DESC');
    final componentRows = await db.query('components', orderBy: 'sort_order ASC');
    final photoRows = await db.query('photos', orderBy: 'sort_order ASC');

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
      (photosByProduct[row['product_id'] as String] ??= []).add(row['file_name'] as String);
    }

    return productRows.map((row) {
      final id = row['id'] as String;
      return Product(
        id: id,
        name: row['name'] as String,
        description: (row['description'] as String?) ?? '',
        salePrice: (row['sale_price'] as num?)?.toDouble() ?? 0,
        photos: photosByProduct[id] ?? const [],
        components: componentsByProduct[id] ?? const [],
        createdAt: DateTime.fromMillisecondsSinceEpoch((row['created_at'] as num?)?.toInt() ?? 0),
        updatedAt: DateTime.fromMillisecondsSinceEpoch((row['updated_at'] as num?)?.toInt() ?? 0),
      );
    }).toList(growable: false);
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
      final existing = await tx.query('products', where: 'id = ?', whereArgs: [product.id], limit: 1);
      if (existing.isEmpty) {
        await tx.insert('products', product.toMap());
      } else {
        await tx.update('products', product.toMap(), where: 'id = ?', whereArgs: [product.id]);
      }
      await tx.delete('components', where: 'product_id = ?', whereArgs: [product.id]);
      for (var i = 0; i < product.components.length; i++) {
        await tx.insert(
          'components',
          product.components[i].toMap(productId: product.id, order: i),
        );
      }
      await tx.delete('photos', where: 'product_id = ?', whereArgs: [product.id]);
      for (var i = 0; i < product.photos.length; i++) {
        await tx.insert('photos', {
          'id': newId(),
          'product_id': product.id,
          'file_name': product.photos[i],
          'sort_order': i,
        });
      }
    });
  }

  Future<void> deleteProduct(String id) async {
    await (await database).delete('products', where: 'id = ?', whereArgs: [id]);
  }

  // ---------------------------------------------------------------- история
  Future<List<ProductionRecord>> getRecords() async {
    final db = await database;
    final recordRows = await db.query('production_records', orderBy: 'created_at DESC');
    final consumptionRows = await db.query('production_consumption');

    final byRecord = <String, List<ConsumptionItem>>{};
    for (final row in consumptionRows) {
      (byRecord[row['record_id'] as String] ??= []).add(ConsumptionItem.fromMap(row));
    }
    return recordRows
        .map((row) => ProductionRecord.fromMap(row, byRecord[row['id'] as String] ?? const []))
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
        items.add(ConsumptionItem(
          id: newId(),
          materialId: component.materialId,
          materialName: material?.name ?? component.materialName,
          quantity: used,
          unit: material?.unit ?? component.unit,
          price: price,
          amount: amount,
        ));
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
        await tx.insert('production_consumption', item.toMap(recordId: record.id));
      }
    });

    return ProductionResult(record: record, lowStockNames: lowNames.toList());
  }

  // ---------------------------------------------------------------- настройки
  Future<AppSettings> getSettings() async {
    final rows = await (await database).query('app_settings');
    final values = {for (final row in rows) row['key'] as String: row['value'] as String};
    final kind = RingtoneKind.values.firstWhere(
      (k) => k.name == values['ringtone'],
      orElse: () => RingtoneKind.alarm,
    );
    return AppSettings(ringtone: kind, soundFile: values['sound_file']);
  }

  Future<void> saveSettings(AppSettings settings) async {
    final db = await database;
    await db.insert(
      'app_settings',
      {'key': 'ringtone', 'value': settings.ringtone.name},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    if (settings.soundFile == null) {
      await db.delete('app_settings', where: 'key = ?', whereArgs: ['sound_file']);
    } else {
      await db.insert(
        'app_settings',
        {'key': 'sound_file', 'value': settings.soundFile!},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }
}
