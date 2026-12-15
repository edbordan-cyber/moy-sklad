package com.antigem.moy_sklad

import android.content.ContentValues
import android.content.Context
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Прямое сохранение файлов в системную папку Downloads.
 * Android 10+: MediaStore.Downloads (без READ/WRITE прав).
 * Android 9 и ниже: прямой путь /storage/emulated/0/Download (WRITE_EXTERNAL_STORAGE).
 */
class DownloadChannel(private val context: Context, engine: FlutterEngine) {
    companion object {
        private const val CHANNEL = "com.antigem.moysklad/download"
    }

    init {
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "saveToDownloads") {
                    try {
                        val sourcePath = call.argument<String>("sourcePath")
                            ?: throw IllegalArgumentException("sourcePath is missing")
                        val displayName = call.argument<String>("displayName")
                            ?: throw IllegalArgumentException("displayName is missing")
                        val mimeType = call.argument<String>("mimeType")
                            ?: "application/octet-stream"
                        result.success(saveToDownloads(sourcePath, displayName, mimeType))
                    } catch (e: Exception) {
                        result.error("SAVE_ERROR", e.message, null)
                    }
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun saveToDownloads(sourcePath: String, displayName: String, mimeType: String): String {
        val source = File(sourcePath)
        if (!source.exists()) throw IllegalArgumentException("Файл-источник не найден: $sourcePath")

        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val resolver = context.contentResolver
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, displayName)
                put(MediaStore.Downloads.MIME_TYPE, mimeType)
                put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("Не удалось создать файл в MediaStore")
            try {
                resolver.openOutputStream(uri)?.use { output ->
                    source.inputStream().use { input -> input.copyTo(output) }
                } ?: throw IllegalStateException("Не удалось открыть поток MediaStore")
            } catch (e: Exception) {
                resolver.delete(uri, null, null)
                throw e
            }
            val update = ContentValues().apply {
                put(MediaStore.Downloads.IS_PENDING, 0)
            }
            resolver.update(uri, update, null, null)
            "/storage/emulated/0/Download/$displayName"
        } else {
            @Suppress("DEPRECATION")
            val dir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
            if (!dir.exists() && !dir.mkdirs()) {
                throw IllegalStateException("Не удалось создать папку Загрузки")
            }
            val target = File(dir, displayName)
            source.copyTo(target, overwrite = true)
            target.absolutePath
        }
    }
}
