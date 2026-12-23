import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/photo_service.dart';
import '../utils.dart';

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;

  const SectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          text.toUpperCase(),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.1,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
      if (trailing != null) trailing!,
    ],
  );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 72,
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 8),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface.withValues(
                  alpha: 0.65,
                ),
              ),
            ),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.add),
              label: Text(actionLabel!),
            ),
          ],
        ],
      ),
    ),
  );
}

class NumberField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? suffix;
  final String? helperText;
  final bool autofocus;
  final bool allowNegative;
  final bool allowEmpty;
  final ValueChanged<String>? onChanged;

  const NumberField({
    super.key,
    required this.controller,
    required this.label,
    this.suffix,
    this.helperText,
    this.autofocus = false,
    this.allowNegative = false,
    this.allowEmpty = false,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    autofocus: autofocus,
    onChanged: onChanged,
    keyboardType: const TextInputType.numberWithOptions(
      decimal: true,
      signed: true,
    ),
    inputFormatters: [
      FilteringTextInputFormatter.allow(
        RegExp(allowNegative ? r'[0-9,.\-]' : r'[0-9,.]'),
      ),
    ],
    decoration: InputDecoration(
      labelText: label,
      suffixText: suffix,
      helperText: helperText,
    ),
    validator: (value) {
      if (allowEmpty && (value ?? '').trim().isEmpty) return null;
      final number = parseDouble(value ?? '');
      if (number == null) return 'Введите число';
      if (!allowNegative && number < 0)
        return 'Значение не может быть отрицательным';
      return null;
    },
  );
}

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Удалить',
  bool danger = true,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Отмена'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: danger ? Colors.red : null,
          ),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Кэш существования внутренних файлов: избавляет от повторных async-проверок
/// при прокрутке списка (каждая карточка больше не обращается к диску заново).
final _StoredImageCache _storedImageCache = _StoredImageCache();

class _StoredImageCache {
  final Map<String, Future<File?>> files = {};
  final Map<String, Future<bool>> assets = {};
}

/// Картинка из внутренней папки приложения (не из галереи).
/// Сначала ищет файл во внутреннем хранилище, если нет — пробует загрузить из assets/images/.
/// Декодирование выполняется асинхронно и кэшируется с учётом плотности экрана:
/// превью остаётся резким, но не загружает в память полный мегапиксельный оригинал.
class StoredImage extends StatelessWidget {
  final String fileName;
  final BoxFit fit;
  final Widget? placeholder;
  final String folder;

  /// Максимальная сторона декодированного превью в логических пикселях.
  /// Null — декодировать по фактическому размеру виджета × devicePixelRatio.
  final double? maxLogicalSize;

  const StoredImage({
    super.key,
    required this.fileName,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.folder = PhotoService.photosDirName,
    this.maxLogicalSize,
  });

  Future<File?> _tryInternalFile() {
    final key = '$folder/$fileName';
    final cached = _storedImageCache.files[key];
    if (cached != null) return cached;
    // Кэшируем только найденные файлы: если фото добавлено в течение сессии,
    // повторная проверка обязательно его найдёт.
    return () async {
      try {
        final file = await PhotoService.instance.fileIn(folder, fileName);
        if (await file.exists()) {
          _storedImageCache.files[key] = Future<File?>.value(file);
          return file;
        }
      } catch (_) {}
      return null;
    }();
  }

  Future<bool> _assetExists(String assetPath) =>
      _storedImageCache.assets.putIfAbsent(
        assetPath,
        () async {
          try {
            await rootBundle.load(assetPath);
            return true;
          } catch (_) {
            return false;
          }
        },
      );

  (int?, int?) _cacheSize(BoxConstraints constraints, double dpr) {
    double? width;
    double? height;
    final limit = maxLogicalSize;
    if (constraints.maxWidth.isFinite && constraints.maxWidth > 0) {
      width = constraints.maxWidth;
      if (limit != null && width > limit) width = limit;
    }
    if (constraints.maxHeight.isFinite && constraints.maxHeight > 0) {
      height = constraints.maxHeight;
      if (limit != null && height > limit) height = limit;
    }
    // Ограничиваем верхний предел декодирования, чтобы не съедать память
    // на очень плотных экранах, сохраняя запас чёткости (до 3x).
    final safeDpr = dpr.clamp(1.0, 3.0);
    // Задаётся только одна сторона, иначе декодер искажает пропорции.
    if (width != null && (height == null || width >= height)) {
      return ((width * safeDpr).round(), null);
    }
    return (null, height == null ? null : (height * safeDpr).round());
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final (cacheWidth, cacheHeight) = _cacheSize(constraints, dpr);
        return FutureBuilder<File?>(
          future: _tryInternalFile(),
          builder: (context, snapshot) {
            if (snapshot.hasData && snapshot.data != null) {
              return Image.file(
                snapshot.data!,
                fit: fit,
                cacheWidth: cacheWidth,
                cacheHeight: cacheHeight,
                filterQuality: FilterQuality.high,
                errorBuilder: (_, __, ___) =>
                    _buildAssetFallback(context, constraints),
              );
            }
            return _buildAssetFallback(context, constraints);
          },
        );
      },
    );
  }

  Widget _buildAssetFallback(BuildContext context, BoxConstraints constraints) {
    final assetPath = 'assets/images/$fileName';
    final (cacheWidth, cacheHeight) =
        _cacheSize(constraints, MediaQuery.devicePixelRatioOf(context));
    return FutureBuilder<bool>(
      future: _assetExists(assetPath),
      builder: (context, assetSnapshot) {
        if (assetSnapshot.hasData && assetSnapshot.data == true) {
          return Image.asset(
            assetPath,
            fit: fit,
            cacheWidth: cacheWidth,
            cacheHeight: cacheHeight,
            filterQuality: FilterQuality.high,
            errorBuilder: (_, __, ___) =>
                placeholder ?? const Icon(Icons.broken_image),
          );
        }
        return placeholder ??
            Container(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
            );
      },
    );
  }
}
