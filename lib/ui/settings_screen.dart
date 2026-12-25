import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/app_store.dart';
import '../models/app_settings.dart';
import '../services/alert_controller.dart';
import '../services/backup_service.dart';
import '../services/material_import_service.dart';
import '../services/photo_service.dart';
import '../services/sound_service.dart';
import '../theme.dart';
import '../utils.dart';
import 'glass.dart';
import 'folder_icon.dart';
import 'widgets.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;

  /// Эффективный цвет фона для расчёта контраста.
  Color _effectiveBackground(AppThemeKind kind, AppSettings settings) {
    final custom = settings.gradientStartColor;
    if (custom != null) return Color(custom);
    if (settings.backgroundGradient) return kind.gradientStart;
    return AppTheme.canvasOf(kind);
  }

  /// Строка выбора цвета: подпись, HEX-поле, палитра, контраст (опционально).
  Widget _colorBlock({
    required String label,
    required String subtitle,
    required int? value,
    required Color fallback,
    required ValueChanged<int> onPick,
    VoidCallback? onClear,
    Color? contrastAgainst,
  }) {
    final effective = value != null ? Color(value) : fallback;
    final contrast =
        contrastAgainst == null ? null : AppTheme.contrastRatio(effective, contrastAgainst);
    final ok = contrast == null || contrast >= 4.5;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ),
              if (onClear != null && value != null)
                TextButton(
                  onPressed: onClear,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Сбросить'),
                ),
            ],
          ),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
          const SizedBox(height: 6),
          _hexColorEditor(
            'HEX (#RRGGBB)',
            TextEditingController(text: hexColor(effective.value)),
            (hex) {
              final parsed = parseHexColor(hex);
              if (parsed != null) onPick(parsed);
            },
          ),
          const SizedBox(height: 8),
          _paletteRow(onPick, current: value ?? fallback.value),
          if (contrast != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  ok ? Icons.check_circle : Icons.warning_amber_rounded,
                  size: 16,
                  color: ok ? Theme.of(context).colorScheme.success : Theme.of(context).colorScheme.warning,
                ),
                const SizedBox(width: 6),
                Text(
                  ok
                      ? 'Контраст с фоном ${contrast.toStringAsFixed(1)}:1 — хорошо'
                      : 'Контраст ${contrast.toStringAsFixed(1)}:1 — низкий, текст может быть плохо виден',
                  style: TextStyle(
                    fontSize: 11,
                    color: ok
                        ? Theme.of(context).colorScheme.success
                        : Theme.of(context).colorScheme.warning,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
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

  Widget _paletteRow(void Function(int argb) onPick, {int? current}) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ...kAccentPalette.map((argb) {
          return GestureDetector(
            onTap: () => onPick(argb),
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: Color(argb),
                shape: BoxShape.circle,
                border: Border.all(color: Theme.of(context).colorScheme.outlineVariant, width: 1),
              ),
            ),
          );
        }),
        ActionChip(
          avatar: const Icon(Icons.palette_outlined, size: 16),
          label: const Text('Палитра'),
          visualDensity: VisualDensity.compact,
          onPressed: () async {
            final picked = await showDialog<int>(
              context: context,
              builder: (_) => _ColorPickerDialog(initial: Color(current ?? kAccentPalette.first)),
            );
            if (picked != null) onPick(picked);
          },
        ),
      ],
    );
  }


  Widget _snowSlider({
    required BuildContext context,
    required String label,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required String display,
    required ValueChanged<double> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
              Text(display, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ],
          ),
          Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            label: display,
            onChanged: onChanged,
          ),
        ],
      ),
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
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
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
        final scheme = Theme.of(context).colorScheme;
        final backgroundGradientOn = settings.backgroundGradient;
        final effStart = settings.gradientStartColor != null
            ? Color(settings.gradientStartColor!)
            : currentTheme.gradientStart;
        final effEnd = settings.gradientEndColor != null
            ? Color(settings.gradientEndColor!)
            : currentTheme.gradientEnd;
        final effMid = settings.gradientMidColor != null
            ? Color(settings.gradientMidColor!)
            : scheme.primary;
        final contrastBg = _effectiveBackground(currentTheme, settings);
        final cardColor = settings.surfaceColor != null
            ? Color(settings.surfaceColor!)
            : AppThemeCard.color(currentTheme);
        final buttonColor = settings.buttonColor != null
            ? Color(settings.buttonColor!)
            : scheme.primary;
        final onButton = AppTheme.onColor(buttonColor);
        final textPrimary = settings.textColor != null
            ? Color(settings.textColor!)
            : scheme.onSurface;
        final textSecondary = settings.textSecondaryColor != null
            ? Color(settings.textSecondaryColor!)
            : scheme.onSurfaceVariant;
        Widget livePreview() {
          final cBg = _effectiveBackground(currentTheme, settings);
          final cStart = settings.gradientStartColor != null ? Color(settings.gradientStartColor!) : currentTheme.gradientStart;
          final cEnd = settings.gradientEndColor != null ? Color(settings.gradientEndColor!) : currentTheme.gradientEnd;
          final cMid = settings.gradientMidColor != null ? Color(settings.gradientMidColor!) : scheme.primary;
          final cCard = settings.surfaceColor != null ? Color(settings.surfaceColor!) : AppThemeCard.color(currentTheme);
          final cBtn = settings.buttonColor != null ? Color(settings.buttonColor!) : scheme.primary;
          final cText = settings.textColor != null ? Color(settings.textColor!) : scheme.onSurface;
          final cText2 = settings.textSecondaryColor != null ? Color(settings.textSecondaryColor!) : scheme.onSurfaceVariant;
          final onBtn = AppTheme.onColor(cBtn);
          return Container(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.outline.withValues(alpha: 0.35)),
              gradient: backgroundGradientOn
                  ? (settings.backgroundGradientKind == 1
                      ? RadialGradient(center: Alignment.center, radius: 1.2, colors: settings.backgroundGradientColorCount >= 3 ? [cStart, cMid, cEnd] : [cStart, cEnd])
                      : LinearGradient(begin: AppTheme.gradientAlignment(settings.gradientDirection).$1, end: AppTheme.gradientAlignment(settings.gradientDirection).$2, colors: settings.backgroundGradientColorCount >= 3 ? [cStart, cMid, cEnd] : [cStart, cEnd]))
                  : null,
              color: backgroundGradientOn ? null : cBg,
            ),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: cCard, borderRadius: BorderRadius.circular(12), border: Border.all(color: scheme.outline.withValues(alpha: 0.25))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text('Образец карточки', style: TextStyle(fontWeight: FontWeight.w700, color: cText)),
                const SizedBox(height: 2),
                Text('Текст на выбранном фоне', style: TextStyle(fontSize: 12, color: cText2)),
                const SizedBox(height: 8),
                Row(children: [
                  FilledButton(onPressed: () {}, style: FilledButton.styleFrom(backgroundColor: cBtn, foregroundColor: onBtn, minimumSize: const Size(0, 34), padding: const EdgeInsets.symmetric(horizontal: 12)), child: const Text('Кнопка')),
                  const SizedBox(width: 10),
                  Icon(Icons.circle, size: 14, color: scheme.primary),
                  const SizedBox(width: 4),
                  Text('Акцент', style: TextStyle(fontSize: 11, color: cText2)),
                ]),
              ]),
            ),
          );
        }
        return Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: false,
                floating: true,
                snap: true,
                title: const Text('Настройки'),
              ),
              SliverToBoxAdapter(
                child: livePreview(),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: Align(alignment: Alignment.centerLeft, child: Text('Живое превью (всегда видно при редактировании)', style: TextStyle(fontSize: 11, color: scheme.onSurface.withValues(alpha: 0.6)))),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
              const SectionTitle('Оформление и тема'),
              const SizedBox(height: 10),
              Card(
                color: AppThemeCard.color(currentTheme),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const ListTile(
                      leading: Icon(Icons.brightness_6_outlined),
                      title: Text('Режим темы'),
                      subtitle: Text('Светлая, тёмная или как в системе'),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: SegmentedButton<int>(
                        segments: const [
                          ButtonSegment(value: 0, label: Text('Системная'), icon: Icon(Icons.brightness_auto, size: 16)),
                          ButtonSegment(value: 1, label: Text('Светлая'), icon: Icon(Icons.light_mode, size: 16)),
                          ButtonSegment(value: 2, label: Text('Тёмная'), icon: Icon(Icons.dark_mode, size: 16)),
                        ],
                        selected: {settings.themeMode.clamp(0, 2)},
                        onSelectionChanged: (values) async {
                          if (values.isEmpty) return;
                          await store.updateSettings(settings.copyWith(themeMode: values.first));
                        },
                      ),
                    ),
                    const Divider(height: 1),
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
                        'Фон, карточки, кнопки и текст — изменения видны сразу',
                      ),
                    ),
                    const Divider(height: 1),
                    // Живой предпросмотр
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Container(
                        height: 132,
                        padding: const EdgeInsets.all(12),
                        alignment: Alignment.centerLeft,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: scheme.outline.withValues(alpha: 0.35),
                          ),
                          gradient: backgroundGradientOn
                              ? (settings.backgroundGradientKind == 1
                                    ? RadialGradient(
                                        center: Alignment.center,
                                        radius: 1.2,
                                        colors:
                                            settings.backgroundGradientColorCount >=
                                                3
                                            ? [effStart, effMid, effEnd]
                                            : [effStart, effEnd],
                                        stops:
                                            settings.backgroundGradientColorCount >=
                                                3
                                            ? const [0.0, 0.5, 1.0]
                                            : null,
                                      )
                                    : LinearGradient(
                                        begin: AppTheme.gradientAlignment(
                                          settings.gradientDirection,
                                        ).$1,
                                        end: AppTheme.gradientAlignment(
                                          settings.gradientDirection,
                                        ).$2,
                                        colors:
                                            settings.backgroundGradientColorCount >=
                                                3
                                            ? [effStart, effMid, effEnd]
                                            : [effStart, effEnd],
                                        stops:
                                            settings.backgroundGradientColorCount >=
                                                3
                                            ? const [0.0, 0.5, 1.0]
                                            : null,
                                      ))
                              : null,
                          color: backgroundGradientOn ? null : contrastBg,
                        ),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                          decoration: BoxDecoration(
                            color: cardColor,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: scheme.outline.withValues(alpha: 0.25),
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Colors.black26,
                                blurRadius: 8,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'ВД-0412 · Водосток',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Остаток: 18 шт · Артикул ВД-0412',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: textSecondary,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  FilledButton(
                                    onPressed: () {},
                                    style: FilledButton.styleFrom(
                                      backgroundColor: buttonColor,
                                      foregroundColor: onButton,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      minimumSize: const Size(0, 32),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      textStyle: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    child: const Text('В производство'),
                                  ),
                                  const SizedBox(width: 10),
                                  Container(
                                    width: 14,
                                    height: 14,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: scheme.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Акцент',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: Text(
                        'Живой предпросмотр: фон, карточка, текст и кнопка',
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    // Тип фона
                    const ListTile(
                      leading: Icon(Icons.format_color_fill),
                      title: Text('Фон приложения'),
                      subtitle: Text('Сплошной цвет или градиент'),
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
                        selected: {settings.backgroundGradient ? 1 : 0},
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
                    if (settings.backgroundGradient) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: SegmentedButton<int>(
                          segments: const [
                            ButtonSegment(
                              value: 0,
                              label: Text('Вниз'),
                              icon: Icon(Icons.arrow_downward, size: 16),
                            ),
                            ButtonSegment(
                              value: 1,
                              label: Text('Вправо'),
                              icon: Icon(Icons.arrow_forward, size: 16),
                            ),
                            ButtonSegment(
                              value: 3,
                              label: Text('Вверх'),
                              icon: Icon(Icons.arrow_upward, size: 16),
                            ),
                            ButtonSegment(
                              value: 2,
                              label: Text('Диаг. ↘'),
                              icon: Icon(Icons.south_east, size: 16),
                            ),
                            ButtonSegment(
                              value: 4,
                              label: Text('Диаг. ↙'),
                              icon: Icon(Icons.south_west, size: 16),
                            ),
                          ],
                          selected: {settings.gradientDirection},
                          onSelectionChanged: (values) async {
                            if (values.isEmpty) return;
                            await store.updateSettings(
                              settings.copyWith(
                                gradientDirection: values.first,
                              ),
                            );
                          },
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: SegmentedButton<int>(
                          segments: const [
                            ButtonSegment(
                              value: 0,
                              label: Text('Линейный'),
                              icon: Icon(Icons.linear_scale, size: 16),
                            ),
                            ButtonSegment(
                              value: 1,
                              label: Text('Радиальный'),
                              icon: Icon(Icons.circle_outlined, size: 16),
                            ),
                          ],
                          selected: {settings.backgroundGradientKind},
                          onSelectionChanged: (values) async {
                            if (values.isEmpty) return;
                            await store.updateSettings(
                              settings.copyWith(
                                backgroundGradientKind: values.first,
                              ),
                            );
                          },
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: SegmentedButton<int>(
                          segments: const [
                            ButtonSegment(
                              value: 2,
                              label: Text('2 цвета'),
                              icon: Icon(Icons.gradient, size: 16),
                            ),
                            ButtonSegment(
                              value: 3,
                              label: Text('3 цвета'),
                              icon: Icon(Icons.palette_outlined, size: 16),
                            ),
                          ],
                          selected: {
                            settings.backgroundGradientColorCount >= 3
                                ? 3
                                : 2,
                          },
                          onSelectionChanged: (values) async {
                            if (values.isEmpty) return;
                            final count = values.first;
                            await store.updateSettings(
                              settings.copyWith(
                                backgroundGradientColorCount: count,
                                clearGradientMidColor: count < 3,
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                    _colorBlock(
                      label: settings.backgroundGradient
                          ? 'Цвет фона А (начало)'
                          : 'Цвет фона',
                      subtitle: 'Фон всех экранов приложения',
                      value: settings.gradientStartColor,
                      fallback: backgroundGradientOn
                          ? currentTheme.gradientStart
                          : AppTheme.canvasOf(currentTheme),
                      onPick: (argb) => store.updateSettings(
                        settings.copyWith(gradientStartColor: argb),
                      ),
                    ),
                    if (settings.backgroundGradient)
                      _colorBlock(
                        label: 'Цвет фона Б (конец)',
                        subtitle: 'Второй цвет градиента фона',
                        value: settings.gradientEndColor,
                        fallback: currentTheme.gradientEnd,
                        onPick: (argb) => store.updateSettings(
                          settings.copyWith(gradientEndColor: argb),
                        ),
                      ),
                    if (settings.backgroundGradient &&
                        settings.backgroundGradientColorCount >= 3)
                      _colorBlock(
                        label: 'Цвет фона В (середина)',
                        subtitle: 'Третий цвет градиента фона',
                        value: settings.gradientMidColor,
                        fallback: scheme.primary,
                        onPick: (argb) => store.updateSettings(
                          settings.copyWith(gradientMidColor: argb),
                        ),
                        onClear: () => store.updateSettings(
                          settings.copyWith(clearGradientMidColor: true),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ActionChip(
                            avatar: Container(
                              width: 18,
                              height: 18,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  colors: [
                                    Color(0xFF0F2027),
                                    Color(0xFF203A43),
                                    Color(0xFF2C5364),
                                  ],
                                ),
                              ),
                            ),
                            label: const Text('Тёмная волна'),
                            onPressed: () => store.updateSettings(
                              settings.copyWith(
                                backgroundGradient: true,
                                backgroundGradientKind: 0,
                                backgroundGradientColorCount: 3,
                                gradientDirection: 2,
                                gradientStartColor: 0xFF0F2027,
                                gradientMidColor: 0xFF203A43,
                                gradientEndColor: 0xFF2C5364,
                              ),
                            ),
                          ),
                          ActionChip(
                            avatar: Container(
                              width: 18,
                              height: 18,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  colors: [
                                    Color(0xFFFF8008),
                                    Color(0xFFFFC837),
                                  ],
                                ),
                              ),
                            ),
                            label: const Text('Закат'),
                            onPressed: () => store.updateSettings(
                              settings.copyWith(
                                backgroundGradient: true,
                                backgroundGradientKind: 0,
                                backgroundGradientColorCount: 2,
                                gradientDirection: 2,
                                gradientStartColor: 0xFFFF8008,
                                clearGradientMidColor: true,
                                gradientEndColor: 0xFFFFC837,
                              ),
                            ),
                          ),
                          ActionChip(
                            avatar: Container(
                              width: 18,
                              height: 18,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  colors: [
                                    Color(0xFF0F172A),
                                    Color(0xFF06B6D4),
                                  ],
                                ),
                              ),
                            ),
                            label: const Text('Океан'),
                            onPressed: () => store.updateSettings(
                              settings.copyWith(
                                backgroundGradient: true,
                                backgroundGradientKind: 1,
                                backgroundGradientColorCount: 2,
                                gradientStartColor: 0xFF0F172A,
                                clearGradientMidColor: true,
                                gradientEndColor: 0xFF06B6D4,
                              ),
                            ),
                          ),
                          ActionChip(
                            avatar: Container(
                              width: 18,
                              height: 18,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0xFF41295A),
                                    Color(0xFF8E2DE2),
                                    Color(0xFFFF6A88),
                                  ],
                                ),
                              ),
                            ),
                            label: const Text('Фиолет'),
                            onPressed: () => store.updateSettings(
                              settings.copyWith(
                                backgroundGradient: true,
                                backgroundGradientKind: 0,
                                backgroundGradientColorCount: 3,
                                gradientDirection: 0,
                                gradientStartColor: 0xFF41295A,
                                gradientMidColor: 0xFF8E2DE2,
                                gradientEndColor: 0xFFFF6A88,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (settings.gradientStartColor != null ||
                        settings.gradientEndColor != null ||
                        settings.gradientMidColor != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () async {
                              await store.updateSettings(
                                settings.copyWith(clearGradientColors: true),
                              );
                            },
                            icon: const Icon(Icons.restore, size: 18),
                            label: const Text('Вернуть цвета темы'),
                          ),
                        ),
                      ),
                    const Divider(height: 1),
                    _colorBlock(
                      label: 'Акцентный цвет',
                      subtitle: 'Кнопки, активные вкладки, индикаторы',
                      value: settings.accentColor,
                      fallback: scheme.primary,
                      onPick: (argb) => store.updateSettings(
                        settings.copyWith(accentColor: argb),
                      ),
                      onClear: () => store.updateSettings(
                        settings.copyWith(clearAccentColor: true),
                      ),
                    ),
                    const Divider(height: 1),
                    _colorBlock(
                      label: 'Цвет карточек и панелей',
                      subtitle: 'Все карточки, панели и диалоги',
                      value: settings.surfaceColor,
                      fallback: AppThemeCard.color(currentTheme),
                      onPick: (argb) => store.updateSettings(
                        settings.copyWith(surfaceColor: argb),
                      ),
                      onClear: () => store.updateSettings(
                        settings.copyWith(clearSurfaceColor: true),
                      ),
                    ),
                    _colorBlock(
                      label: 'Цвет кнопок',
                      subtitle: 'Основные кнопки действий',
                      value: settings.buttonColor,
                      fallback: scheme.primary,
                      onPick: (argb) => store.updateSettings(
                        settings.copyWith(buttonColor: argb),
                      ),
                      onClear: () => store.updateSettings(
                        settings.copyWith(clearButtonColor: true),
                      ),
                    ),
                    const Divider(height: 1),
                    _colorBlock(
                      label: 'Основной текст',
                      subtitle: 'Заголовки и основной текст',
                      value: settings.textColor,
                      fallback: scheme.onSurface,
                      onPick: (argb) => store.updateSettings(
                        settings.copyWith(textColor: argb),
                      ),
                      onClear: () => store.updateSettings(
                        settings.copyWith(clearTextColor: true),
                      ),
                      contrastAgainst: contrastBg,
                    ),
                    _colorBlock(
                      label: 'Второстепенный текст',
                      subtitle: 'Подписи, подсказки и второстепенная информация',
                      value: settings.textSecondaryColor,
                      fallback: scheme.onSurfaceVariant,
                      onPick: (argb) => store.updateSettings(
                        settings.copyWith(textSecondaryColor: argb),
                      ),
                      onClear: () => store.updateSettings(
                        settings.copyWith(clearTextSecondaryColor: true),
                      ),
                      contrastAgainst: contrastBg,
                    ),
                    const Divider(height: 1),
                    const ListTile(
                      leading: Icon(Icons.view_module_outlined),
                      title: Text('Плитки папок и карточек'),
                      subtitle: Text(
                        'Собственный градиент, прозрачность (стекло), '
                        'обводка и тень для карточек каталога',
                      ),
                    ),
                    SwitchListTile(
                      secondary: const Icon(Icons.gradient_outlined),
                      title: const Text('Градиент плиток'),
                      subtitle: const Text(
                        'Начало и конец задаются ниже (направление — как у фона)',
                      ),
                      value: settings.cardGradientEnabled,
                      onChanged: (value) async {
                        await store.updateSettings(
                          settings.copyWith(cardGradientEnabled: value),
                        );
                      },
                    ),
                    _colorBlock(
                      label: 'Градиент плиток: начало',
                      subtitle: 'Первый цвет плиток папок и карточек',
                      value: settings.cardGradientStartColor,
                      fallback: scheme.primary,
                      onPick: (argb) => store.updateSettings(
                        settings.copyWith(
                          cardGradientEnabled: true,
                          cardGradientStartColor: argb,
                        ),
                      ),
                      onClear: () => store.updateSettings(
                        settings.copyWith(clearCardGradientStartColor: true),
                      ),
                    ),
                    _colorBlock(
                      label: 'Градиент плиток: конец',
                      subtitle: 'Второй цвет плиток папок и карточек',
                      value: settings.cardGradientEndColor,
                      fallback: scheme.secondary,
                      onPick: (argb) => store.updateSettings(
                        settings.copyWith(
                          cardGradientEnabled: true,
                          cardGradientEndColor: argb,
                        ),
                      ),
                      onClear: () => store.updateSettings(
                        settings.copyWith(clearCardGradientEndColor: true),
                      ),
                    ),
                    _colorBlock(
                      label: 'Обводка плиток',
                      subtitle: 'Цвет рамки папок и карточек',
                      value: settings.cardBorderColor,
                      fallback: scheme.outline,
                      onPick: (argb) => store.updateSettings(
                        settings.copyWith(cardBorderColor: argb),
                      ),
                      onClear: () => store.updateSettings(
                        settings.copyWith(clearCardBorderColor: true),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text('Прозрачность плиток (стекло)'),
                          ),
                          Text(
                            '${(settings.cardOpacity.clamp(0.3, 1.0) * 100).round()}%',
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                      child: Slider(
                        value: settings.cardOpacity.clamp(0.3, 1.0),
                        min: 0.3,
                        max: 1.0,
                        divisions: 7,
                        label:
                            '${(settings.cardOpacity.clamp(0.3, 1.0) * 100).round()}%',
                        onChanged: (v) {
                          store.updateSettings(
                            settings.copyWith(cardOpacity: v),
                          );
                        },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text('Тень и свечение плиток'),
                          ),
                          Text(
                            '${settings.cardShadowIntensity.clamp(0.0, 2.0).toStringAsFixed(1)}×',
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                      child: Slider(
                        value: settings.cardShadowIntensity.clamp(0.0, 2.0),
                        min: 0.0,
                        max: 2.0,
                        divisions: 8,
                        label:
                            '${settings.cardShadowIntensity.clamp(0.0, 2.0).toStringAsFixed(1)}×',
                        onChanged: (v) {
                          store.updateSettings(
                            settings.copyWith(cardShadowIntensity: v),
                          );
                        },
                      ),
                    ),
                    const Divider(height: 1),
                    // Сброс всех настроек темы
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: Row(
                        children: [
                          Icon(
                            Icons.restart_alt,
                            color: scheme.onSurface.withValues(alpha: 0.7),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Вернуть все цвета к стандартным',
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurface.withValues(alpha: 0.7),
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () async {
                              await store.updateSettings(
                                settings.copyWith(
                                  themeIndex: 0,
                                  gradientDirection: 2,
                                  backgroundGradient: false,
                                  clearGradientColors: true,
                                  clearAccentColor: true,
                                  clearSurfaceColor: true,
                                  clearButtonColor: true,
                                  clearTextColor: true,
                                  clearTextSecondaryColor: true,
                                  backgroundGradientKind: 0,
                                  backgroundGradientColorCount: 2,
                                  cardGradientEnabled: false,
                                  clearCardGradientStartColor: true,
                                  clearCardGradientEndColor: true,
                                  clearCardBorderColor: true,
                                  cardOpacity: 1.0,
                                  cardShadowIntensity: 0.0,
                                ),
                              );
                            },
                            icon: const Icon(Icons.restore, size: 18),
                            label: const Text('Сбросить на стандартную тему'),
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
                    Padding(
                      padding: EdgeInsets.fromLTRB(16, 4, 16, 16),
                      child: Text(
                        'Все эффекты реализованы на нативных виджетах Flutter '
                        '(BackdropFilter, BoxDecoration, LinearGradient) без '
                        'сторонних движков. Строгий режим полностью отключает '
                        'размытие, тени и анимации.',
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              const SectionTitle('Снегопад'),
              const SizedBox(height: 10),
              Card(
                color: AppThemeCard.color(currentTheme),
                child: Column(
                  children: [
                    SwitchListTile(
                      secondary: const Icon(Icons.ac_unit),
                      title: const Text('Падающие снежинки'),
                      subtitle: const Text('Зимняя анимация поверх экранов приложения'),
                      value: settings.snowEnabled,
                      onChanged: (v) async {
                        await store.updateSettings(settings.copyWith(snowEnabled: v));
                      },
                    ),
                    if (settings.snowEnabled) ...[
                      _snowSlider(
                        context: context,
                        label: 'Количество снежинок',
                        value: settings.snowCount,
                        min: 20,
                        max: 200,
                        divisions: 18,
                        display: settings.snowCount.round().toString(),
                        onChanged: (v) => store.updateSettings(settings.copyWith(snowCount: v)),
                      ),
                      _snowSlider(
                        context: context,
                        label: 'Размер снежинок',
                        value: settings.snowSize,
                        min: 2,
                        max: 10,
                        divisions: 16,
                        display: settings.snowSize.toStringAsFixed(1),
                        onChanged: (v) => store.updateSettings(settings.copyWith(snowSize: v)),
                      ),
                      _snowSlider(
                        context: context,
                        label: 'Скорость падения',
                        value: settings.snowSpeed,
                        min: 0.2,
                        max: 2.0,
                        divisions: 18,
                        display: settings.snowSpeed.toStringAsFixed(2),
                        onChanged: (v) => store.updateSettings(settings.copyWith(snowSpeed: v)),
                      ),
                      _snowSlider(
                        context: context,
                        label: 'Прозрачность (видимость)',
                        value: settings.snowOpacity,
                        min: 0.1,
                        max: 1.0,
                        divisions: 18,
                        display: '${(settings.snowOpacity * 100).round()}%',
                        onChanged: (v) => store.updateSettings(settings.copyWith(snowOpacity: v)),
                      ),
                      const SizedBox(height: 8),
                    ],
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
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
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
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.download_outlined),
                      title: const Text('Импортировать склад материалов из бэкапа'),
                      subtitle: const Text(
                        'Загрузит 11 позиций (гофры, отводы, трубу, фланцы) с фото из встроенного бэкапа. '
                        'Если материалы уже есть — обновит фото.',
                      ),
                      onTap: _busy
                          ? null
                          : () async {
                              setState(() => _busy = true);
                              try {
                                await MaterialImportService.instance.forceImport(store);
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Склад материалов успешно импортирован!'),
                                    ),
                                  );
                                }
                              } catch (e) {
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('Ошибка импорта: $e')),
                                  );
                                }
                              } finally {
                                if (mounted) setState(() => _busy = false);
                              }
                            },
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(16, 4, 16, 16),
                      child: Text(
                        'Используйте бэкап перед обновлением APK: данные, фотографии и настройки сохранятся.\n'
                        'Кнопка выше импортирует ТОЛЬКО материалы (гофры, отводы, трубу, фланцы) — изделия, каталог и история не затрагиваются.',
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12),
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
                  icon: Icon(
                    Icons.warning_amber_rounded,
                    color: Theme.of(context).colorScheme.danger,
                  ),
                  label: const Text('Показать все критические остатки'),
                ),
              ),
            ],
          )),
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
                  : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.06),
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
                color: selected ? scheme.primary : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            title,
            style: TextStyle(
              fontSize: 11,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? scheme.primary : Theme.of(context).colorScheme.onSurfaceVariant,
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
                  : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.06),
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
                color: selected ? scheme.primary : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            names[index],
            style: TextStyle(
              fontSize: 10,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? scheme.primary : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ]), // SliverChildListDelegate
      ), // SliverList
    ), // SliverPadding
  ], // slivers
), // CustomScrollView
); // Scaffold
  }
}

class _ColorPickerDialog extends StatefulWidget {
  final Color initial;
  const _ColorPickerDialog({required this.initial});
  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog> {
  late double h, s, v, a;
  @override
  void initState() {
    super.initState();
    final hsv = HSVColor.fromColor(widget.initial);
    h = hsv.hue; s = hsv.saturation; v = hsv.value; a = widget.initial.opacity;
  }
  Color get _color => HSVColor.fromAHSV(a, h, s, v).toColor();
  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Выбор цвета'),
      content: SizedBox(
        width: 320,
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(height: 180, width: double.infinity, child: LayoutBuilder(builder: (context, c) {
            final w=c.maxWidth; final hh=c.maxHeight;
            void pick(Offset p){ setState((){ s=(p.dx/w).clamp(0.0,1.0); v=1.0-(p.dy/hh).clamp(0.0,1.0); }); }
            return GestureDetector(
              onPanDown:(d)=>pick(d.localPosition), onPanUpdate:(d)=>pick(d.localPosition),
              child: Stack(children:[
                Container(decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), gradient: LinearGradient(colors:[Colors.white, HSVColor.fromAHSV(1,h,1,1).toColor()]))),
                Container(decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), gradient: const LinearGradient(begin: Alignment.topCenter,end: Alignment.bottomCenter, colors:[Colors.transparent, Colors.black]))),
                Positioned(left:(s*w)-7, top:((1-v)*hh)-7, child: Container(width:14,height:14, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white,width:2), color:_color))),
              ]),
            );
          })),
          const SizedBox(height: 12),
          const Align(alignment: Alignment.centerLeft, child: Text('Оттенок', style: TextStyle(fontSize:12))),
          Slider(min:0,max:360,value:h, onChanged:(val)=>setState(()=>h=val), activeColor: HSVColor.fromAHSV(1,h,1,1).toColor()),
          Container(height:10, margin: const EdgeInsets.symmetric(horizontal: 12), decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), gradient: const LinearGradient(colors:[Color(0xFFFF0000),Color(0xFFFFFF00),Color(0xFF00FF00),Color(0xFF00FFFF),Color(0xFF0000FF),Color(0xFFFF00FF),Color(0xFFFF0000)]))),
          const SizedBox(height: 8),
          const Align(alignment: Alignment.centerLeft, child: Text('Прозрачность', style: TextStyle(fontSize:12))),
          Slider(min:0,max:1,value:a, onChanged:(val)=>setState(()=>a=val)),
          const SizedBox(height: 6),
          Row(children:[Container(width:40,height:40, decoration: BoxDecoration(color:_color, borderRadius: BorderRadius.circular(8), border: Border.all(color: Theme.of(context).colorScheme.outlineVariant))), const SizedBox(width:10), Text('#${_color.value.toRadixString(16).padLeft(8,'0').toUpperCase()}', style: const TextStyle(fontFamily:'monospace'))]),
        ])),
      ),
      actions:[
        TextButton(onPressed: ()=>Navigator.pop(context), child: const Text('Отмена')),
        FilledButton(onPressed: ()=>Navigator.pop(context, _color.value), child: const Text('Выбрать')),
      ],
    );
  }
}
