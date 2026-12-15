import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/app_store.dart';
import '../models/app_settings.dart';
import '../services/alert_controller.dart';
import '../services/backup_service.dart';
import '../services/photo_service.dart';
import '../services/sound_service.dart';
import 'widgets.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;

  Future<void> _pickSound(AppStore store) async {
    try {
      final picked = await PhotoService.instance.pickAudioFile();
      if (picked == null) return;
      final name = await PhotoService.instance.copyAudioFile(picked);
      if (name == null || !mounted) return;
      await store.updateSettings(
        store.settings.copyWith(ringtone: RingtoneKind.file, soundFile: name),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Аудиофайл скопирован во внутреннюю папку приложения')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e')));
    }
  }

  Future<void> _testSound(AppStore store) async {
    try {
      await SoundService.instance.play(store.settings);
      await Future<void>.delayed(const Duration(seconds: 4));
      await SoundService.instance.stop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Не удалось воспроизвести: $e')));
    }
  }

  Future<void> _createBackup() async {
    setState(() => _busy = true);
    try {
      final result = await BackupService.createBackup();
      if (!mounted) return;
      final share = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Резервная копия создана'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Архив сохранён в папке «Загрузки»:'),
              const SizedBox(height: 8),
              Text(result.savedPath, style: const TextStyle(fontSize: 12, color: Colors.white70)),
              const SizedBox(height: 12),
              const Text('Архив содержит базу данных, фотографии, звуки и настройки.'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Закрыть'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogContext, true),
              icon: const Icon(Icons.share),
              label: const Text('Поделиться'),
            ),
          ],
        ),
      );
      if (share == true) {
        await Share.shareXFiles(
          [XFile(result.sharePath)],
          subject: 'Резервная копия «Мой склад»',
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Не удалось создать копию: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore(AppStore store) async {
    try {
      final path = await PhotoService.instance.pickBackupArchive();
      if (path == null || !mounted) return;
      final ok = await confirmAction(
        context,
        title: 'Восстановить данные?',
        message: 'Текущие материалы, изделия, фото, история и настройки будут ЗАМЕНЕНЫ данными из архива.',
        confirmLabel: 'Восстановить',
      );
      if (!ok || !mounted) return;
      setState(() => _busy = true);
      await BackupService.restoreFrom(path);
      await store.reload();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Данные восстановлены'),
          content: const Text('База данных и фотографии загружены из архива. Приложение обновило данные.'),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Готово'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Не удалось восстановить: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Настройки')),
        body: Consumer<AppStore>(
          builder: (context, store, _) {
            final settings = store.settings;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                const SectionTitle('Оповещения'),
                const SizedBox(height: 10),
                Card(
                  color: const Color(0xFF172126),
                  child: Column(
                    children: [
                      const ListTile(
                        leading: Icon(Icons.notifications_active_outlined),
                        title: Text('Мелодия тревоги'),
                        subtitle: Text('Звук при остатке ниже порога или в минусе'),
                      ),
                      ...RingtoneKind.values.map(
                        (kind) => RadioListTile<RingtoneKind>(
                          value: kind,
                          groupValue: settings.ringtone,
                          title: Text(kind.label),
                          onChanged: (value) async {
                            if (value == null) return;
                            await store.updateSettings(settings.copyWith(ringtone: value));
                          },
                        ),
                      ),
                      if (settings.ringtone == RingtoneKind.file)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                          child: Text(
                            settings.soundFile == null
                                ? 'Файл не выбран — будет использовано системное уведомление'
                                : 'Файл: ${settings.soundFile}',
                            style: const TextStyle(color: Colors.white60, fontSize: 13),
                          ),
                        ),
                      ListTile(
                        leading: const Icon(Icons.audio_file_outlined),
                        title: const Text('Выбрать аудиофайл с телефона'),
                        subtitle: const Text('MP3, M4A, OGG, WAV, FLAC'),
                        onTap: () => _pickSound(store),
                      ),
                      ListTile(
                        leading: const Icon(Icons.volume_up),
                        title: const Text('Проверить звук'),
                        onTap: () => _testSound(store),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                const SectionTitle('Резервное копирование'),
                const SizedBox(height: 10),
                Card(
                  color: const Color(0xFF172126),
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.backup_outlined),
                        title: const Text('Создать резервную копию'),
                        subtitle: const Text('SQLite + фото + звуки + настройки → ZIP в «Загрузки»'),
                        trailing: _busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : null,
                        onTap: _busy ? null : _createBackup,
                      ),
                      ListTile(
                        leading: const Icon(Icons.restore),
                        title: const Text('Восстановить из копии'),
                        subtitle: const Text('Выбрать ZIP-архив и заменить текущие данные'),
                        onTap: _busy ? null : () => _restore(store),
                      ),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 4, 16, 16),
                        child: Text(
                          'Используйте бэкап перед обновлением APK: данные и фотографии сохранятся.',
                          style: TextStyle(color: Colors.white54, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                const SectionTitle('О приложении'),
                const SizedBox(height: 10),
                Card(
                  color: const Color(0xFF172126),
                  child: const ListTile(
                    leading: Icon(Icons.info_outline),
                    title: Text('Мой склад'),
                    subtitle: Text('Версия 1.0.0 • Полностью офлайн • Данные хранятся на устройстве'),
                  ),
                ),
                const SizedBox(height: 16),
                Center(
                  child: TextButton.icon(
                    onPressed: () => AlertController.instance.showLowStock(
                      store.lowStockMaterials.map((m) => m.name).toList(),
                      settings,
                    ),
                    icon: const Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
                    label: const Text('Показать все критические остатки'),
                  ),
                ),
              ],
            );
          },
        ),
      );
}
