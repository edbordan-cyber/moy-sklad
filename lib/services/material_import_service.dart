import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/app_store.dart';
import '../models/material_item.dart';
import '../models/material_category.dart';
import '../services/photo_service.dart';
import '../utils.dart';

/// Сервис для разового импорта материалов из бэкапа при первом запуске.
class MaterialImportService {
  MaterialImportService._();

  static final MaterialImportService instance = MaterialImportService._();

  static const _importedFlagKey = 'materials_imported_from_backup';
  static const _importDataAsset = 'assets/import_data/materials_import.json';
  static const _importPhotosDir = 'assets/import_data/material_photos';

  /// Проверяет, нужно ли выполнять импорт, и выполняет его при необходимости.
  /// Всегда дополнительно восстанавливает недостающие фото материалов:
  /// файлы копируются из ассетов во внутреннюю папку, пути в базе
  /// приводятся к именам файлов — дубликаты позиций не создаются.
  Future<void> ensureImported(AppStore store) async {
    final prefs = await SharedPreferences.getInstance();

    if (prefs.getBool(_importedFlagKey) != true) {
      // Если в базе уже есть материалы — считаем, что импорт не нужен
      if (store.materials.isNotEmpty) {
        await prefs.setBool(_importedFlagKey, true);
      } else {
        await _performImport(store);
        await prefs.setBool(_importedFlagKey, true);
        return;
      }
    }

    await restoreMissingPhotos(store);
  }

  /// Восстанавливает фото материалов из ассетов и чинит ссылки в базе.
  /// Безопасно вызывать на каждом запуске: копируются только отсутствующие
  /// файлы, существующие позиции и их данные не меняются.
  Future<void> restoreMissingPhotos(AppStore store) async {
    try {
      // 1. Копируем недостающие файлы из ассетов во внутреннюю папку.
      await _copyMaterialPhotos();

      // 2. Приводим записи о фото к именам файлов внутри устройства.
      var changed = false;
      for (final material in store.materials) {
        if (material.photos.isEmpty) continue;
        final normalized = <String>[];
        for (final raw in material.photos) {
          final name = p.basename(raw.trim());
          if (name.isEmpty || normalized.contains(name)) {
            changed = true;
            continue;
          }
          if (name != raw) changed = true;
          normalized.add(name);
        }
        if (normalized.length != material.photos.length ||
            normalized.join(',') != material.photos.join(',')) {
          changed = true;
          await store.saveMaterial(material.copyWith(photos: normalized));
        }
      }
      if (changed) await store.reload();
    } catch (e) {
      print('Failed to restore material photos: $e');
    }
  }

  /// Выполняет импорт материалов и категорий из JSON-ассета.
  Future<void> _performImport(AppStore store) async {
    try {
      // 1. Загружаем JSON
      final jsonString = await rootBundle.loadString(_importDataAsset);
      final data = jsonDecode(jsonString) as Map<String, dynamic>;

      // 2. Копируем фото материалов во внутреннюю папку
      await _copyMaterialPhotos();

      // 3. Импортируем категории материалов
      final categoriesJson = data['material_categories'] as List<dynamic>;
      for (final catJson in categoriesJson) {
        final category = MaterialCategory(
          id: catJson['id'] as String,
          name: catJson['name'] as String,
          createdAt: DateTime.fromMillisecondsSinceEpoch(catJson['created_at'] as int),
        );
        await store.saveMaterialCategory(category);
      }

      // 4. Импортируем материалы
      final materialsJson = data['materials'] as List<dynamic>;
      for (final matJson in materialsJson) {
        final photoNamesStr = matJson['photo_names'] as String;
        final photosList = photoNamesStr.isEmpty ? <String>[] : [photoNamesStr];

        final material = MaterialItem(
          id: matJson['id'] as String,
          name: matJson['name'] as String,
          unit: matJson['unit'] as String,
          stock: (matJson['stock'] as num).toDouble(),
          price: (matJson['price'] as num).toDouble(),
          minThreshold: (matJson['min_threshold'] as num).toDouble(),
          categoryId: matJson['category_id'] as String?,
          photos: photosList,
          compatibilityTags: matJson['compat_tags'] as String? ?? '',
          sortOrder: matJson['sort_order'] as int? ?? 0,
          createdAt: DateTime.fromMillisecondsSinceEpoch(matJson['created_at'] as int),
          updatedAt: DateTime.fromMillisecondsSinceEpoch(matJson['updated_at'] as int),
        );
        await store.saveMaterial(material);
      }
    } catch (e) {
      // Логируем ошибку, но не падаем
      print('Material import failed: $e');
    }
  }

  /// Копирует фото материалов из ассетов во внутреннюю папку приложения.
  Future<void> _copyMaterialPhotos() async {
    try {
      // Получаем список файлов в директории ассетов
      final manifest = await rootBundle.loadString('AssetManifest.json');
      final manifestMap = jsonDecode(manifest) as Map<String, dynamic>;

      final photoFiles = manifestMap.keys
          .where((path) => path.startsWith(_importPhotosDir))
          .toList();

      for (final assetPath in photoFiles) {
        final fileName = p.basename(assetPath);
        final targetFile = await PhotoService.instance.fileIn(
          PhotoService.materialPhotosDirName,
          fileName,
        );

        if (!await targetFile.exists()) {
          final data = await rootBundle.load(assetPath);
          await targetFile.writeAsBytes(data.buffer.asUint8List());
        }
      }
    } catch (e) {
      print('Failed to copy material photos: $e');
    }
  }

  /// Принудительно выполняет импорт (для кнопки в настройках).
  Future<void> forceImport(AppStore store) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_importedFlagKey, false);
    await _performImport(store);
    await prefs.setBool(_importedFlagKey, true);
    await store.reload();
  }

  /// Обновляет фото для существующих материалов (без создания дубликатов).
  Future<void> updateMaterialPhotos(AppStore store) async {
    try {
      // Копируем фото из ассетов
      await _copyMaterialPhotos();

      // Загружаем JSON с данными материалов
      final jsonString = await rootBundle.loadString(_importDataAsset);
      final data = jsonDecode(jsonString) as Map<String, dynamic>;
      final materialsJson = data['materials'] as List<dynamic>;

      for (final matJson in materialsJson) {
        final id = matJson['id'] as String;
        final photoNamesStr = matJson['photo_names'] as String;
        if (photoNamesStr.isEmpty) continue;

        final existingMaterial = store.materialById(id);
        if (existingMaterial != null) {
          final photosList = [photoNamesStr];
          // Обновляем только фото, не меняя другие данные
          if (!existingMaterial.photos.contains(photoNamesStr)) {
            final updated = existingMaterial.copyWith(photos: photosList);
            await store.saveMaterial(updated);
          }
        }
      }
    } catch (e) {
      print('Failed to update material photos: $e');
    }
  }

  /// Сбрасывает флаг импорта (для тестирования).
  Future<void> resetImportFlag() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_importedFlagKey);
  }
}