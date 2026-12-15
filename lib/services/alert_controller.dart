import 'package:flutter/material.dart';

import '../models/app_settings.dart';
import '../utils.dart';
import 'sound_service.dart';

/// Глобальный контроллер тревожных оповещений.
class AlertController {
  AlertController._();

  static final AlertController instance = AlertController._();

  /// Позволяет показывать диалог из любого места приложения.
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  /// Яркий диалог + громкий сигнал при достижении/превышении порога.
  Future<void> showLowStock(List<String> names, AppSettings settings) async {
    if (names.isEmpty) return;
    await SoundService.instance.play(settings);
    final context = navigatorKey.currentContext;
    if (context != null && context.mounted) {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: const Color(0xFF2A1215),
          surfaceTintColor: Colors.red,
          icon: Container(
            padding: const EdgeInsets.all(12),
            decoration: const BoxDecoration(
              color: Colors.red,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.warning_amber_rounded,
              color: Colors.white,
              size: 32,
            ),
          ),
          title: const Text(
            'ЗАКАНЧИВАЮТСЯ МАТЕРИАЛЫ!',
            style: TextStyle(
              color: Colors.redAccent,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Остаток ниже минимального порога или ушёл в минус:',
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 12),
                ...names.map(
                  (name) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: Colors.redAccent,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('ПОНЯТНО'),
            ),
          ],
        ),
      );
    }
    await SoundService.instance.stop();
  }

  /// Проверка после ручного изменения остатка / после производства.
  Future<void> checkAndAlert(
    Iterable<String> candidateNames,
    AppSettings settings, {
    required bool Function(String name) isLow,
  }) async {
    final names = candidateNames.where(isLow).toSet().toList();
    await showLowStock(names, settings);
  }

  static String describeLow(List<String> names) =>
      names.map((n) => '• $n').join('\n');

  static String stampNow() => dateTimeStr(DateTime.now());
}
