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
              style: const TextStyle(color: Colors.white60),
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

/// Картинка из внутренней папки приложения (не из галереи).
/// Сначала ищет файл во внутреннем хранилище, если нет — пробует загрузить из assets/images/.
class StoredImage extends StatelessWidget {
  final String fileName;
  final BoxFit fit;
  final Widget? placeholder;
  final String folder;

  const StoredImage({
    super.key,
    required this.fileName,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.folder = PhotoService.photosDirName,
  });

  Future<File?> _tryInternalFile() async {
    try {
      final file = await PhotoService.instance.fileIn(folder, fileName);
      if (await file.exists()) return file;
    } catch (_) {}
    return null;
  }

  Future<bool> _assetExists(String assetPath) async {
    try {
      await rootBundle.load(assetPath);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<File?>(
    future: _tryInternalFile(),
    builder: (context, snapshot) {
      if (snapshot.hasData && snapshot.data != null) {
        return Image.file(
          snapshot.data!,
          fit: fit,
          errorBuilder: (_, __, ___) => _buildAssetFallback(),
        );
      }
      return _buildAssetFallback();
    },
  );

  Widget _buildAssetFallback() {
    final assetPath = 'assets/images/$fileName';
    return FutureBuilder<bool>(
      future: _assetExists(assetPath),
      builder: (context, assetSnapshot) {
        if (assetSnapshot.hasData && assetSnapshot.data == true) {
          return Image.asset(
            assetPath,
            fit: fit,
            errorBuilder: (_, __, ___) =>
                placeholder ?? const Icon(Icons.broken_image),
          );
        }
        return placeholder ?? Container(color: const Color(0xFF263238));
      },
    );
  }
}
