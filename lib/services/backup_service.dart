import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../data/app_database.dart';
import '../utils.dart';
import 'download_channel.dart';
import 'photo_service.dart';

class BackupResult {
  final String savedPath;
  final String sharePath;

  const BackupResult({required this.savedPath, required this.sharePath});
}

/// Создание и восстановление ZIP-бэкапа (БД + фото + звуки + настройки).
abstract final class BackupService {
  static Future<BackupResult> createBackup() async {
    final dbPath = await AppDatabase.instance.path;
    final photoDir = await PhotoService.instance.photoDir;
    final materialPhotoDir = await PhotoService.instance.materialPhotoDir;
    final categoryPhotoDir = await PhotoService.instance.categoryPhotoDir;
    final soundDir = await PhotoService.instance.soundDir;

    // Закрываем БД, чтобы файл был в консистентном состоянии.
    await AppDatabase.instance.close();
    try {
      final archive = Archive();

      final dbBytes = await File(dbPath).readAsBytes();
      archive.addFile(
        ArchiveFile(
          'database/${AppDatabase.fileName}',
          dbBytes.length,
          dbBytes,
        ),
      );

      await _addDirectory(archive, photoDir, 'photos');
      await _addDirectory(archive, materialPhotoDir, 'material_photos');
      await _addDirectory(archive, categoryPhotoDir, 'category_photos');
      await _addDirectory(archive, soundDir, 'sounds');

      final infoBytes = utf8.encode(
        jsonEncode({
          'app': 'Мой склад',
          'version': 2,
          'created_at': DateTime.now().toIso8601String(),
          'database': AppDatabase.fileName,
        }),
      );
      archive.addFile(
        ArchiveFile('backup_info.json', infoBytes.length, infoBytes),
      );

      final zipped = ZipEncoder().encode(archive);
      if (zipped == null)
        throw const FormatException('Не удалось упаковать архив');

      final temp = await getTemporaryDirectory();
      final name = 'MoySklad_Backup_${fileStamp()}.zip';
      final tempFile = File(p.join(temp.path, name));
      await tempFile.writeAsBytes(zipped);

      final saved = await DownloadChannel.saveFile(
        sourcePath: tempFile.path,
        displayName: name,
        mimeType: 'application/zip',
      );
      return BackupResult(savedPath: saved, sharePath: tempFile.path);
    } finally {
      await AppDatabase.instance.reopen();
    }
  }

  static Future<void> _addDirectory(
    Archive archive,
    Directory dir,
    String prefix,
  ) async {
    if (!await dir.exists()) return;
    for (final entity in dir.listSync(followLinks: false)) {
      if (entity is File) {
        final bytes = await entity.readAsBytes();
        archive.addFile(
          ArchiveFile(
            '$prefix/${p.basename(entity.path)}',
            bytes.length,
            bytes,
          ),
        );
      }
    }
  }

  /// Восстановление: заменяет БД, фото и звуки, затем БД переоткрывается.
  static Future<void> restoreFrom(String zipPath) async {
    final bytes = await File(zipPath).readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);

    final temp = await getTemporaryDirectory();
    final extractDir = Directory(
      p.join(
        temp.path,
        'moy_sklad_restore_${DateTime.now().microsecondsSinceEpoch}',
      ),
    );
    await extractDir.create(recursive: true);

    try {
      var foundDb = false;
      for (final file in archive.files) {
        if (!file.isFile) continue;
        final name = file.name.replaceAll('\\', '/');
        if (name.contains('..')) continue; // защита от path traversal
        final out = File(p.join(extractDir.path, name));
        await out.parent.create(recursive: true);
        final content = file.content;
        final bytes = content is String
            ? utf8.encode(content)
            : content as List<int>;
        await out.writeAsBytes(bytes);
        if (name.toLowerCase().endsWith('/${AppDatabase.fileName}') ||
            name.toLowerCase() == AppDatabase.fileName) {
          foundDb = true;
        }
      }
      if (!foundDb) {
        throw const FormatException(
          'В архиве нет файла базы данных moy_sklad.db',
        );
      }

      final restoredDb = File(
        p.join(extractDir.path, 'database', AppDatabase.fileName),
      );
      if (!await restoredDb.exists()) {
        throw const FormatException(
          'Не найден файл database/${AppDatabase.fileName}',
        );
      }
      final raf = await restoredDb.open();
      final header = await raf.read(16);
      await raf.close();
      if (String.fromCharCodes(header.take(15)) != 'SQLite format 3') {
        throw const FormatException('Файл базы данных повреждён');
      }

      await AppDatabase.instance.close();

      final photosDir = await PhotoService.instance.photoDir;
      final materialPhotosDir = await PhotoService.instance.materialPhotoDir;
      final categoryPhotosDir = await PhotoService.instance.categoryPhotoDir;
      final soundsDir = await PhotoService.instance.soundDir;
      await PhotoService.instance.clearPhotos();
      await PhotoService.instance.clearMaterialPhotos();
      await PhotoService.instance.clearCategoryPhotos();
      await PhotoService.instance.clearSounds();
      await _copyFolder(p.join(extractDir.path, 'photos'), photosDir);
      await _copyFolder(
        p.join(extractDir.path, 'material_photos'),
        materialPhotosDir,
      );
      await _copyFolder(
        p.join(extractDir.path, 'category_photos'),
        categoryPhotosDir,
      );
      await _copyFolder(p.join(extractDir.path, 'sounds'), soundsDir);

      final targetDb = await AppDatabase.instance.path;
      final targetFile = File(targetDb);
      if (await targetFile.exists()) await targetFile.delete();
      await restoredDb.copy(targetDb);

      await AppDatabase.instance.reopen();
    } catch (e) {
      // При любой ошибке база должна снова быть открыта.
      await AppDatabase.instance.reopen();
      rethrow;
    } finally {
      if (await extractDir.exists()) await extractDir.delete(recursive: true);
    }
  }

  static Future<void> _copyFolder(String source, Directory target) async {
    final dir = Directory(source);
    if (!await dir.exists()) return;
    for (final entity in dir.listSync(followLinks: false)) {
      if (entity is File) {
        await entity.copy(p.join(target.path, p.basename(entity.path)));
      }
    }
  }
}
