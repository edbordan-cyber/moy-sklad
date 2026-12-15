import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/app_store.dart';
import '../models/app_settings.dart';
import '../services/alert_controller.dart';
import '../services/backup_service.dart';
import '../services/photo_service.dart';
import '../services/sound_service.dart';
import '../theme.dart';
import '../utils.dart';
import 'folder_icon.dart';
import 'glass.dart';
import 'widgets.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;

  final _startHex = TextEditingController();
  final _endHex = TextEditingController();
  late Color _previewStart;
  late Color _previewEnd;
  late int _previewDirection;

  @override
  void initState() {
    super.initState();
    final settings = context.read<AppStore>().settings;
    final kind =
        AppThemeKind.values[settings.themeIndex % AppThemeKind.values.length];
    final gradient = AppTheme.gradient(
      kind,
      direction: settings.gradientDirection,
      startColor: settings.gradientStartColor,
      endColor: settings.gradientEndColor,
    );
    _previewStart = gradient.colors.first;
    _previewEnd = gradient.colors.last;
    _previewDirection = settings.gradientDirection;
    _startHex.text = hexColor(_previewStart.value);
    _endHex.text = hexColor(_previewEnd.value);
  }

  @override
  void dispose() {
    _startHex.dispose();
    _endHex.dispose();
    super.dispose();
  }

  /// Мгновенно обновляет предпросмотр и сохраняет настройку в БД.
  Future<void> _applyGradient(AppStore store, AppSettings next) async {
    final kind =
        AppThemeKind.values[next.themeIndex % AppThemeKind.values.length];
    final gradient = AppTheme.gradient(
      kind,
      direction: next.gradientDirection,
      startColor: next.gradientStartColor,
      endColor: next.gradientEndColor,
    );
    if (!mounted) return;
    setState(() {
      _previewStart = gradient.colors.first;
      _previewEnd = gradient.colors.last;
      _previewDirection = next.gradientDirection;
      _startHex.text = hexColor(_previewStart.value);
      _endHex.text = hexColor(_previewEnd.value);
    });
    await store.updateSettings(next);
  }

  Widget _hexColorEditor(
    String label,
    TextEditingController controller,
    ValueChanged<String> onChanged,
  ) {
    return TextFormField(
      controller: controller,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        hintText: '#00BFA5',
        helperText: 'HEX-код или выберите цвет ниже',
        prefixIcon: const Icon(Icons.colorize_outlined),
      ),
    );
  }

  Widget _paletteRow(void Function(int argb) onPick) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: kAccentPalette.map((argb) {
        return GestureDetector(
          onTap: () => onPick(argb),
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: Color(argb),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white30, width: 1),
            ),
          ),
        );
      }).toList(),
    );
  }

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
        const SnackBar(
          content: Text('Аудиофайл скопирован во внутреннюю папку приложения'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Ошибка: $e')));
    }
  }

  Future<void> _testSound(AppStore store) async {
    try {
      await SoundService.instance.play(store.settings);
      await Future<void>.delayed(const Duration(seconds: 4));
      await SoundService.instance.stop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Не удалось воспроизвести: $e')));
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
              Text(
                result.savedPath,
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
              const SizedBox(height: 12),
              const Text(
                'Архив содержит базу данных, фотографии, звуки, настройки и категории.',
              ),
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
        await Share.shareXFiles([
          XFile(result.sharePath),
        ], subject: 'Резервная копия «Мой склад»');
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Не удалось создать копию: $e')));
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
          content: const Text(
            'База данных, фотографии, настройки и категории загружены из архива. Приложение обновило данные.',
          ),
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
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Не удалось восстановить: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Превью темы: градиентная плашка с названием и подзаголовком.
  Widget _themePreview(
    BuildContext context,
    AppThemeKind kind,
    bool isSelected,
    VoidCallback onTap,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 150,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isSelected
                ? scheme.primary
                : scheme.outline.withValues(alpha: 0.35),
            width: isSelected ? 2.5 : 1,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(17),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 52,
                decoration: BoxDecoration(gradient: AppTheme.gradient(kind)),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 44,
                        height: 12,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      if (isSelected)
                        const Icon(
                          Icons.check_circle,
                          size: 18,
                          color: Colors.white,
                        ),
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                color: scheme.surface,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      kind.label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                    Text(
                      kind.subtitle,
                      style: TextStyle(
                        fontSize: 10,
                        color: scheme.onSurface.withValues(alpha: 0.6),
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppStore>(
      builder: (context, store, _) {
        final settings = store.settings;
        final currentTheme = AppThemeKind
            .values[settings.themeIndex % AppThemeKind.values.length];
        return Scaffold(
          appBar: AppBar(title: const Text('Настройки')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              const SectionTitle('Оформление и тема'),
              const SizedBox(height: 10),
              Card(
                color: AppThemeCard.color(currentTheme),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const ListTile(
                      leading: Icon(Icons.palette_outlined),
                      title: Text('Дизайнерские темы'),
                      subtitle: Text(
                        '8 тем с градиентами для фона, шапки и кнопок',
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: AppThemeKind.values.map((kind) {
                          final isSelected =
                              settings.themeIndex ==
                              AppThemeKind.values.indexOf(kind);
                          return _themePreview(
                            context,
                            kind,
                            isSelected,
                            () async {
                              await store.updateSettings(
                                settings.copyWith(
                                  themeIndex: AppThemeKind.values.indexOf(kind),
                                ),
                              );
                            },
                          );
                        }).toList(),
                      ),
                    ),
                    const Divider(height: 1),
                    const ListTile(
                      leading: Icon(Icons.color_lens_outlined),
                      title: Text('Акцентный цвет'),
                      subtitle: Text('Кнопки, активные вкладки и выделение'),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          GestureDetector(
                            onTap: () async {
                              await store.updateSettings(
                                settings.copyWith(clearAccentColor: true),
                              );
                            },
                            child: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: AppTheme.gradient(currentTheme),
                                border: Border.all(
                                  color: settings.accentColor == null
                                      ? Theme.of(context).colorScheme.primary
                                      : Theme.of(context).colorScheme.outline
                                            .withValues(alpha: 0.4),
                                  width: settings.accentColor == null ? 3 : 1,
                                ),
                              ),
                              child: const Icon(
                                Icons.auto_awesome,
                                size: 16,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          ...kAccentPalette.map((argb) {
                            final selected = settings.accentColor == argb;
                            return GestureDetector(
                              onTap: () async {
                                await store.updateSettings(
                                  settings.copyWith(accentColor: argb),
                                );
                              },
                              child: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Color(argb),
                                  border: Border.all(
                                    color: selected
                                        ? Theme.of(context).colorScheme.primary
                                        : Theme.of(context).colorScheme.outline
                                              .withValues(alpha: 0.4),
                                    width: selected ? 3 : 1,
                                  ),
                                ),
                                child: selected
                                    ? const Icon(
                                        Icons.check,
                                        size: 18,
                                        color: Colors.white,
                                      )
                                    : null,
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    const ListTile(
                      leading: Icon(Icons.apps_outlined),
                      title: Text('Стиль иконок'),
                      subtitle: Text('Контурные, залитые или двухцветные'),
                    ),
                    RadioListTile<int>(
                      title: const Text('Контурные (стиль iOS / SF Symbols)'),
                      value: 0,
                      groupValue: settings.iconStyle,
                      onChanged: (v) async {
                        if (v == null) return;
                        await store.updateSettings(
                          settings.copyWith(iconStyle: v),
                        );
                      },
                    ),
                    RadioListTile<int>(
                      title: const Text('Залитые / объёмные'),
                      value: 1,
                      groupValue: settings.iconStyle,
                      onChanged: (v) async {
                        if (v == null) return;
                        await store.updateSettings(
                          settings.copyWith(iconStyle: v),
                        );
                      },
                    ),
                    RadioListTile<int>(
                      title: const Text('Двухцветные с градиентом'),
                      value: 2,
                      groupValue: settings.iconStyle,
                      onChanged: (v) async {
                        if (v == null) return;
                        await store.updateSettings(
                          settings.copyWith(iconStyle: v),
                        );
                      },
                    ),
                    const Divider(height: 1),
                    const ListTile(
                      leading: Icon(Icons.blur_on),
                      title: Text('Свой градиент'),
                      subtitle: Text(
                        'Направление, цвет Точки А и Точки Б с мгновенным предпросмотром',
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SegmentedButton<int>(
                            segments: const [
                              ButtonSegment(
                                value: 0,
                                label: Text('Сверху вниз'),
                                icon: Icon(Icons.arrow_downward, size: 16),
                              ),
                              ButtonSegment(
                                value: 1,
                                label: Text('Слева направо'),
                                icon: Icon(Icons.arrow_forward, size: 16),
                              ),
                              ButtonSegment(
                                value: 2,
                                label: Text('По диагонали'),
                                icon: Icon(Icons.south_east, size: 16),
                              ),
                            ],
                            selected: {settings.gradientDirection},
                            onSelectionChanged: (values) async {
                              if (values.isEmpty) return;
                              await _applyGradient(
                                store,
                                settings.copyWith(
                                  gradientDirection: values.first,
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 14),
                          Container(
                            height: 76,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              gradient: LinearGradient(
                                begin: AppTheme.gradientAlignment(
                                  _previewDirection,
                                ).$1,
                                end: AppTheme.gradientAlignment(
                                  _previewDirection,
                                ).$2,
                                colors: [_previewStart, _previewEnd],
                              ),
                              border: Border.all(
                                color: Theme.of(context).colorScheme.outline
                                    .withValues(alpha: 0.4),
                              ),
                            ),
                            child: const Center(
                              child: Text(
                                'Предпросмотр градиента',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  shadows: [
                                    Shadow(
                                      color: Colors.black54,
                                      blurRadius: 4,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          _hexColorEditor(
                            'Точка А — начальный цвет',
                            _startHex,
                            (value) async {
                              final parsed = parseHexColor(value);
                              if (parsed == null) return;
                              await _applyGradient(
                                store,
                                settings.copyWith(gradientStartColor: parsed),
                              );
                            },
                          ),
                          const SizedBox(height: 8),
                          _paletteRow((argb) async {
                            await _applyGradient(
                              store,
                              settings.copyWith(gradientStartColor: argb),
                            );
                          }),
                          const SizedBox(height: 16),
                          _hexColorEditor('Точка Б — конечный цвет', _endHex, (
                            value,
                          ) async {
                            final parsed = parseHexColor(value);
                            if (parsed == null) return;
                            await _applyGradient(
                              store,
                              settings.copyWith(gradientEndColor: parsed),
                            );
                          }),
                          const SizedBox(height: 8),
                          _paletteRow((argb) async {
                            await _applyGradient(
                              store,
                              settings.copyWith(gradientEndColor: argb),
                            );
                          }),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () async {
                                await _applyGradient(
                                  store,
                                  settings.copyWith(clearGradientColors: true),
                                );
                              },
                              icon: const Icon(Icons.restore),
                              label: const Text('Сбросить на цвет темы'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: Text(
                        'Текущая тема: ${currentTheme.label}',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface
                              .withValues(alpha: 0.6),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              const SectionTitle('Редактор тем'),
              const SizedBox(height: 10),
              Card(
                color: AppThemeCard.color(currentTheme),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const ListTile(
                      leading: Icon(Icons.color_lens_outlined),
                      title: Text('Редактор тем'),
                      subtitle: Text(
                        'Настройте цвета фона, акцентов и элементов интерфейса',
                      ),
                    ),
                    const Divider(height: 1),
                    // Тип фона
                    const ListTile(
                      leading: Icon(Icons.format_color_fill),
                      title: Text('Тип фона приложения'),
                      subtitle: Text(
                        'Однотонный цвет или градиент',
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: SegmentedButton<int>(
                        segments: const [
                          ButtonSegment(
                            value: 0,
                            label: Text('Однотонный'),
                            icon: Icon(Icons.format_color_fill, size: 16),
                          ),
                          ButtonSegment(
                            value: 1,
                            label: Text('Градиент'),
                            icon: Icon(Icons.linear_scale, size: 16),
                          ),
                        ],
                        selected: {
                          settings.backgroundGradient ? 1 : 0,
                        },
                        onSelectionChanged: (values) async {
                          if (values.isEmpty) return;
                          await store.updateSettings(
                            settings.copyWith(
                              backgroundGradient: values.first == 1,
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Фоновый цвет / градиент
                    _hexColorEditor(
                      'Начальный цвет фона',
                      TextEditingController(
                        text: hexColor(settings.backgroundStartColor ??
                            AppTheme._themeColors[
                                    AppThemeKind.values[
                                            settings.themeIndex %
                                                AppThemeKind.values.length]
                                        ?.gradientStart ??
                                    0xFF0B1013)
                                .value),
                      ),
                      (value) async {
                        final parsed = parseHexColor(value);
                        if (parsed == null) return;
                        await store.updateSettings(
                          settings.copyWith(backgroundStartColor: parsed),
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    _paletteRow((argb) async {
                      await store.updateSettings(
                        settings.copyWith(backgroundStartColor: argb),
                      );
                    }),
                    const SizedBox(height: 16),
                    _hexColorEditor(
                      'Конечный цвет фона',
                      TextEditingController(
                        text: hexColor(settings.backgroundEndColor ??
                            AppTheme._themeColors[
                                    AppThemeKind.values[
                                            settings.themeIndex %
                                                AppThemeKind.values.length]
                                        ?.gradientEnd ??
                                    0xFF00BFA5)
                                .value),
                      ),
                      (value) async {
                        final parsed = parseHexColor(value);
                        if (parsed == null) return;
                        await store.updateSettings(
                          settings.copyWith(backgroundEndColor: parsed),
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    _paletteRow((argb) async {
                      await store.updateSettings(
                        settings.copyWith(backgroundEndColor: argb),
                      ),
                    }),
                    const SizedBox(height: 16),
                    // Акцентный цвет
                    const ListTile(
                      leading: Icon(Icons.color_lens_outlined),
                      title: Text('Акцентный цвет'),
                      subtitle: Text(
                        'Кнопки, активные вкладки, индикаторы',
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          GestureDetector(
                            onTap: () async {
                              await store.updateSettings(
                                settings.copyWith(clearAccentColor: true),
                              );
                            },
                            child: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: AppTheme.gradient(currentTheme),
                                border: Border.all(
                                  color: settings.accentColor == null
                                      ? Theme.of(context).colorScheme.primary
                                      : Theme.of(context)
                                          .colorScheme
                                          .outline
                                          .withValues(alpha: 0.4),
                                  width: settings.accentColor == null ? 3 : 1,
                                ),
                              ),
                              child: const Icon(
                                Icons.auto_awesome,
                                size: 16,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          ...kAccentPalette.map((argb) {
                            final selected = settings.accentColor == argb;
                            return GestureDetector(
                              onTap: () async {
                                await store.updateSettings(
                                  settings.copyWith(accentColor: argb),
                                );
                              },
                              child: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Color(argb),
                                  border: Border.all(
                                    color: selected
                                        ? Theme.of(context).colorScheme.primary
                                        : Theme.of(context)
                                            .colorScheme
                                            .outline
                                            .withValues(alpha: 0.4),
                                    width: selected ? 3 : 1,
                                  ),
                                ),
                                child: selected
                                    ? const Icon(
                                        Icons.check,
                                        size: 18,
                                        color: Colors.white,
                                      )
                                    : null,
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    // Кнопка сброса
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Row(
                        children: [
                          TextButton.icon(
                            onPressed: () async {
                              await store.updateSettings(
                                settings.copyWith(
                                  clearGradientColors: true,
                                  accentColor: null,
                                  backgroundStartColor: null,
                                  backgroundEndColor: null,
                                  backgroundGradient: false,
                                ),
                              );
                            },
                            icon: const Icon(Icons.restore),
                            label: const Text('Сбросить до стандартной темы'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              const SectionTitle('Теги и поиск'),
              const SizedBox(height: 10),
              Card(
                color: AppThemeCard.color(currentTheme),
                child: Column(
                  children: [
                    SwitchListTile(
                      value: settings.autoFillCompatibility,
                      onChanged: (value) async {
                        await store.updateSettings(
                          settings.copyWith(autoFillCompatibility: value),
                        );
                      },
                      secondary: const Icon(Icons.lightbulb_outline),
                      title: const Text('Автозаполнение тегов'),
                      subtitle: const Text(
                        'При создании связанных позиций автоматически подставляет '
                        'артикул/теги источника в примечание (например, в заказах на отгрузку)',
                      ),
                    ),
                    const Divider(height: 1),
                    const ListTile(
                      leading: Icon(Icons.info_outline),
                      title: Text('Как работает поиск'),
                      subtitle: Text(
                        'Поиск в каталоге идёт по всему дереву папок и по складам сразу '
                        'по названию и по артикулу/SKU: достаточно ввести часть слова или '
                        'кода — спецсимвол «#» перед артикулом не нужен и игнорируется. '
                        'В результатах показываются и папки (нажатие открывает папку), '
                        'и изделия (нажатие открывает карточку).',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              const SectionTitle('Интерфейс и рендеринг'),
              const SizedBox(height: 10),
              Card(
                color: AppThemeCard.color(currentTheme),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const ListTile(
                      leading: Icon(Icons.auto_mode_outlined),
                      title: Text('Визуальные эффекты и производительность'),
                      subtitle: Text(
                        'Настройте внешний вид или отключите эффекты для '
                        'максимальной скорости и экономии батареи',
                      ),
                    ),
                    SwitchListTile(
                      value: settings.strictMode,
                      onChanged: (value) async {
                        final next = value;
                        await store.updateSettings(
                          settings.copyWith(
                            strictMode: next,
                            glassEffect: next ? false : settings.glassEffect,
                            shadow3d: next ? false : settings.shadow3d,
                            specularHighlights: next
                                ? false
                                : settings.specularHighlights,
                          ),
                        );
                      },
                      secondary: const Icon(Icons.speed_outlined),
                      title: const Text('Строгий режим'),
                      subtitle: Text(
                        settings.strictMode
                            ? 'Включён: плоский интерфейс без эффектов'
                            : 'Выкл: все визуальные эффекты активны',
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurface
                              .withValues(alpha: 0.65),
                        ),
                      ),
                    ),
                    if (!settings.strictMode) ...[
                      SwitchListTile(
                        value: settings.glassEffect,
                        onChanged: (value) async {
                          await store.updateSettings(
                            settings.copyWith(glassEffect: value),
                          );
                        },
                        secondary: Icon(Icons.blur_on),
                        title: const Text('Прозрачность и стекло'),
                        subtitle: const Text(
                          'Размытие фона (blur) и полупрозрачные поверхности окон',
                        ),
                      ),
                      SwitchListTile(
                        value: settings.shadow3d,
                        onChanged: (value) async {
                          await store.updateSettings(
                            settings.copyWith(shadow3d: value),
                          );
                        },
                        secondary: const Icon(Icons.layers),
                        title: const Text('3D-рельеф и тени'),
                        subtitle: const Text(
                          'Многослойные тени, фаски и объём иконок и карточек',
                        ),
                      ),
                      SwitchListTile(
                        value: settings.specularHighlights,
                        onChanged: (value) async {
                          await store.updateSettings(
                            settings.copyWith(specularHighlights: value),
                          );
                        },
                        secondary: const Icon(Icons.highlight_outlined),
                        title: const Text('Динамические блики'),
                        subtitle: const Text(
                          'Плавные световые переливы по граням элементов',
                        ),
                      ),
                      const Divider(height: 1),
                      const ListTile(
                        leading: Icon(Icons.widgets_outlined),
                        title: Text('Форма плиток иконок'),
                        subtitle: Text(
                          'Стиль углов плиток папок и иконок в интерфейсе',
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            _tileShapeChip(
                              context,
                              0,
                              'Squircle',
                              'Строгий квадрат со скруглением iOS',
                              settings.fxTileShape,
                              settings.fxIconPreset,
                              store,
                            ),
                            _tileShapeChip(
                              context,
                              1,
                              'Круг',
                              'Инженерный циферблат',
                              settings.fxTileShape,
                              settings.fxIconPreset,
                              store,
                            ),
                            _tileShapeChip(
                              context,
                              2,
                              'Шестиугольник',
                              'Гайка / Индустриальный стиль',
                              settings.fxTileShape,
                              settings.fxIconPreset,
                              store,
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      const ListTile(
                        leading: Icon(Icons.image_outlined),
                        title: Text('Стиль иконок (пресеты)'),
                        subtitle: Text(
                          'Оптическое стекло, металл, титан, рельеф или плоский вектор',
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: List.generate(5, (index) {
                            return _iconPresetChip(
                              context,
                              index,
                              settings.fxIconPreset,
                              store,
                            );
                          }),
                        ),
                      ),
                    ],
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 4, 16, 16),
                      child: Text(
                        'Все эффекты реализованы на нативных виджетах Flutter '
                        '(BackdropFilter, BoxDecoration, LinearGradient) без '
                        'сторонних движков. Строгий режим полностью отключает '
                        'размытие, тени и анимации.',
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              const SectionTitle('Оповещения'),
              const SizedBox(height: 10),
              Card(
                color: AppThemeCard.color(currentTheme),
                child: Column(
                  children: [
                    const ListTile(
                      leading: Icon(Icons.notifications_active_outlined),
                      title: Text('Мелодия тревоги'),
                      subtitle: Text(
                        'Звук при остатке ниже порога или в минусе',
                      ),
                    ),
                    ...RingtoneKind.values.map(
                      (kind) => RadioListTile<RingtoneKind>(
                        value: kind,
                        groupValue: settings.ringtone,
                        title: Text(kind.label),
                        onChanged: (value) async {
                          if (value == null) return;
                          await store.updateSettings(
                            settings.copyWith(ringtone: value),
                          );
                        },
                      ),
                    ),
                    if (settings.ringtone == RingtoneKind.file)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        child: Text(
                          settings.soundFile == null
                              ? 'Файл не выбран — будет использовано системное уведомление'
                              : 'Файл: ${settings.soundFile}',
                          style: const TextStyle(
                            color: Colors.white60,
                            fontSize: 13,
                          ),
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
                color: AppThemeCard.color(currentTheme),
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.backup_outlined),
                      title: const Text('Создать резервную копию'),
                      subtitle: const Text(
                        'SQLite + фото + звуки + настройки + категории → ZIP в «Загрузки»',
                      ),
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
                      subtitle: const Text(
                        'Выбрать ZIP-архив и заменить текущие данные',
                      ),
                      onTap: _busy ? null : () => _restore(store),
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 4, 16, 16),
                      child: Text(
                        'Используйте бэкап перед обновлением APK: данные, фотографии и настройки сохранятся.',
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
                color: AppThemeCard.color(currentTheme),
                child: const ListTile(
                  leading: Icon(Icons.info_outline),
                  title: Text('Мой склад'),
                  subtitle: Text(
                    'Версия 1.0.0 • Полностью офлайн • Данные хранятся на устройстве',
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: TextButton.icon(
                  onPressed: () => AlertController.instance.showLowStock(
                    store.lowStockMaterials.map((m) => m.name).toList(),
                    settings,
                  ),
                  icon: const Icon(
                    Icons.warning_amber_rounded,
                    color: Colors.redAccent,
                  ),
                  label: const Text('Показать все критические остатки'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Чип выбора формы плитки иконки с стеклянным превью.
  Widget _tileShapeChip(
    BuildContext context,
    int index,
    String title,
    String subtitle,
    int current,
    int preset,
    AppStore store,
  ) {
    final selected = index == current;
    final shape = tileShapeFromIndex(index);
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: () async {
        await store.updateSettings(store.settings.copyWith(tileShape: index));
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: ShapeDecoration(
              shape: tileShapeBorder(shape, 18),
              color: selected
                  ? scheme.primary.withValues(alpha: 0.22)
                  : Colors.white.withValues(alpha: 0.06),
              shadows: selected && store.settings.fxShadow
                  ? Glass.depth(
                      enabled: true,
                      shadow: Colors.black,
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    )
                  : [],
            ),
            child: Center(
              child: Icon(
                index == 0
                    ? Icons.home_outlined
                    : index == 1
                    ? Icons.circle_outlined
                    : Icons.hexagon_outlined,
                size: 20,
                color: selected ? scheme.primary : Colors.white70,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            title,
            style: TextStyle(
              fontSize: 11,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? scheme.primary : Colors.white70,
            ),
          ),
        ],
      ),
    );
  }

  /// Чип выбора пресета иконок.
  Widget _iconPresetChip(
    BuildContext context,
    int index,
    int current,
    AppStore store,
  ) {
    final selected = index == current;
    final scheme = Theme.of(context).colorScheme;
    final names = [
      'Optical Glass',
      'Anodized Aluminum',
      'Dark Titanium',
      'Soft Depth 3D',
      'Flat Precision',
    ];
    final icons = [
      Icons.auto_awesome_outlined,
      Icons.construction,
      Icons.home,
      Icons.layers_outlined,
      Icons.filter_alt,
    ];
    return GestureDetector(
      onTap: () async {
        await store.updateSettings(store.settings.copyWith(iconPreset: index));
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: ShapeDecoration(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(selected ? 14 : 18),
              ),
              color: selected
                  ? scheme.primary.withValues(alpha: 0.22)
                  : Colors.white.withValues(alpha: 0.06),
              shadows: selected && store.settings.fxShadow
                  ? Glass.depth(
                      enabled: true,
                      shadow: Colors.black,
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    )
                  : [],
            ),
            child: Center(
              child: Icon(
                icons[index],
                size: 18,
                color: selected ? scheme.primary : Colors.white70,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            names[index],
            style: TextStyle(
              fontSize: 10,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? scheme.primary : Colors.white70,
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
