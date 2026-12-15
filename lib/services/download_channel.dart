import 'package:flutter/services.dart';

/// Сохранение файла напрямую в системную папку «Загрузки» через MediaStore
/// (Android 10+) либо напрямую в Download для Android 9 и ниже.
abstract final class DownloadChannel {
  static const MethodChannel _channel = MethodChannel(
    'com.antigem.moysklad/download',
  );

  static Future<String> saveFile({
    required String sourcePath,
    required String displayName,
    required String mimeType,
  }) async {
    try {
      final result = await _channel.invokeMethod<String>('saveToDownloads', {
        'sourcePath': sourcePath,
        'displayName': displayName,
        'mimeType': mimeType,
      });
      return result ?? '/storage/emulated/0/Download/$displayName';
    } on PlatformException catch (e) {
      throw Exception(
        'Не удалось сохранить в Загрузки: ${e.message ?? e.code}',
      );
    }
  }
}
