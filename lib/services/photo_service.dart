import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../utils.dart';

/// Все фотографии и звуки хранятся во внутренней папке приложения,
/// поэтому не зависят от галереи и сохраняются при обновлении APK.
class PhotoService {
  PhotoService._();

  static final PhotoService instance = PhotoService._();

  static const photosDirName = 'product_photos';
  static const materialPhotosDirName = 'material_photos';
  static const categoryPhotosDirName = 'category_photos';
  static const soundsDirName = 'sounds';

  final ImagePicker _picker = ImagePicker();

  Future<Directory> get photoDir async => _dir(photosDirName);

  /// Фотографии материалов хранятся отдельно от фото изделий,
  /// но тоже во внутренней папке приложения и попадают в бэкап.
  Future<Directory> get materialPhotoDir async => _dir(materialPhotosDirName);

  /// Кастомные иконки (фото) папок каталога.
  Future<Directory> get categoryPhotoDir async => _dir(categoryPhotosDirName);

  Future<Directory> get soundDir async => _dir(soundsDirName);

  Future<Directory> _dir(String name) async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, name));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<File> fileIn(String folder, String name) async {
    final dir = await _dir(folder);
    return File(p.join(dir.path, p.basename(name)));
  }

  Future<File> photoFile(String name) => fileIn(photosDirName, name);

  Future<File> materialPhotoFile(String name) =>
      fileIn(materialPhotosDirName, name);

  Future<File> categoryPhotoFile(String name) =>
      fileIn(categoryPhotosDirName, name);

  Future<File> soundFile(String name) => fileIn(soundsDirName, name);

  /// Копирует выбранное изображение во внутреннее хранилище и возвращает имя файла.
  Future<String> copyImage(XFile image, {String folder = photosDirName}) async {
    final dir = await _dir(folder);
    var ext = p.extension(image.path).toLowerCase();
    if (ext.isEmpty) ext = '.jpg';
    final name = '${newId()}$ext';
    final target = File(p.join(dir.path, name));
    await File(image.path).copy(target.path);
    return name;
  }

  /// Копирует фото материала в отдельную внутреннюю папку.
  Future<String> copyMaterialImage(XFile image) =>
      copyImage(image, folder: materialPhotosDirName);

  /// Копирует кастомную иконку папки в отдельную внутреннюю папку.
  Future<String> copyCategoryImage(XFile image) =>
      copyImage(image, folder: categoryPhotosDirName);

  /// Удаляет кастомную иконку папки.
  Future<void> deleteCategoryPhoto(String name) =>
      deletePhoto(name, folder: categoryPhotosDirName);

  /// Копирует выбранный аудиофайл во внутреннее хранилище.
  Future<String?> copyAudioFile(PlatformFile file) async {
    final path = file.path;
    if (path == null) return null;
    var ext = p.extension(path).toLowerCase();
    if (ext.isEmpty) ext = '.mp3';
    final dir = await soundDir;
    final name = '${newId()}$ext';
    await File(path).copy(p.join(dir.path, name));
    return name;
  }

  Future<void> deletePhoto(String name, {String folder = photosDirName}) async {
    final file = await fileIn(folder, name);
    if (await file.exists()) await file.delete();
  }

  Future<void> deleteMaterialPhoto(String name) =>
      deletePhoto(name, folder: materialPhotosDirName);

  Future<void> deleteSound(String name) async {
    final file = await soundFile(name);
    if (await file.exists()) await file.delete();
  }

  /// Удаляет файлы, которые не привязаны ни к одному изделию.
  /// [referenced] — все имена фото из базы, а не только текущего изделия.
  Future<void> keepOnlyPhotos(
    Iterable<String> referenced, {
    String folder = photosDirName,
  }) async {
    final dir = await _dir(folder);
    final allowed = referenced.map(p.basename).toSet();
    for (final entity in dir.listSync(followLinks: false)) {
      if (entity is File && !allowed.contains(p.basename(entity.path))) {
        await entity.delete();
      }
    }
  }

  /// Удаляет фото материалов, которые больше не привязаны ни к одному материалу.
  Future<void> keepOnlyMaterialPhotos(Iterable<String> referenced) =>
      keepOnlyPhotos(referenced, folder: materialPhotosDirName);

  Future<void> clearPhotos() async => _clear(await photoDir);

  Future<void> clearMaterialPhotos() async => _clear(await materialPhotoDir);

  Future<void> clearCategoryPhotos() async => _clear(await categoryPhotoDir);

  Future<void> clearSounds() async => _clear(await soundDir);

  Future<void> _clear(Directory dir) async {
    if (await dir.exists()) {
      for (final entity in dir.listSync(followLinks: false)) {
        if (entity is File) await entity.delete();
      }
    }
  }

  Future<XFile?> pickFromCamera() => _picker.pickImage(
    source: ImageSource.camera,
    imageQuality: 85,
    maxWidth: 2400,
  );

  Future<List<XFile>> pickFromGallery() async {
    final files = await _picker.pickMultiImage(
      imageQuality: 85,
      maxWidth: 2400,
    );
    return files;
  }

  Future<PlatformFile?> pickAudioFile() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['mp3', 'm4a', 'aac', 'ogg', 'wav', 'flac'],
    );
    return file;
  }

  /// Выбор ZIP-архива с устройства для восстановления.
  Future<String?> pickBackupArchive() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    return file?.path;
  }
}
