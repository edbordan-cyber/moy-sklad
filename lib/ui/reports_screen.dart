import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/app_store.dart';
import '../services/download_channel.dart';
import '../services/report_service.dart';
import '../utils.dart';
import 'widgets.dart';
import 'history_screen.dart';
import 'settings_screen.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  ReportPeriod _period = ReportPeriod.month;
  bool _excel = true;
  bool _busy = false;

  Future<void> _createReport() async {
    final store = context.read<AppStore>();
    setState(() => _busy = true);
    try {
      final records = ReportService.filterRecords(store.records, _period);
      final extension = _excel ? 'xlsx' : 'docx';
      final bytes = _excel
          ? ReportService.buildXlsx(
              materials: store.materials,
              products: store.products,
              records: records,
            )
          : ReportService.buildDocx(
              materials: store.materials,
              products: store.products,
              records: records,
              period: _period,
            );

      final name = 'Vypiska_MoySklad_${fileStamp()}.$extension';
      final temp = await getTemporaryDirectory();
      final tempFile = File(p.join(temp.path, name));
      await tempFile.writeAsBytes(bytes);

      final savedPath = await DownloadChannel.saveFile(
        sourcePath: tempFile.path,
        displayName: name,
        mimeType: _excel
            ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
            : 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Файл сохранён в Загрузки: $savedPath')),
      );

      await Share.shareXFiles(
        [XFile(tempFile.path)],
        subject: 'Выписка «Мой склад»',
        text: 'Выписка за период: ${_period.label}',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Не удалось создать выписку: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: CustomScrollView(
      slivers: [
        SliverAppBar(
          pinned: false,
          floating: true,
          snap: true,
          title: const Text('Выписки / Отчёты'),
          actions: [
            IconButton(
              tooltip: 'История операций',
              icon: const Icon(Icons.history_rounded),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const HistoryScreen()),
              ),
            ),
            IconButton(
              tooltip: 'Настройки',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SettingsScreen()),
              ),
            ),
          ],
        ),
        Consumer<AppStore>(
          builder: (context, store, _) {
            final records = ReportService.filterRecords(store.records, _period);
            return SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  const SectionTitle('Период'),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: ReportPeriod.values
                        .map(
                          (period) => ChoiceChip(
                            label: Text(period.label),
                            selected: _period == period,
                            onSelected: (_) => setState(() => _period = period),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 24),
                  const SectionTitle('Формат файла'),
                  const SizedBox(height: 10),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                        value: true,
                        icon: Icon(Icons.table_chart_outlined),
                        label: Text('Excel .xlsx'),
                      ),
                      ButtonSegment(
                        value: false,
                        icon: Icon(Icons.description_outlined),
                        label: Text('Word .docx'),
                      ),
                    ],
                    selected: {_excel},
                    onSelectionChanged: (values) =>
                        setState(() => _excel = values.first),
                  ),
                  const SizedBox(height: 24),
                  const SectionTitle('Что попадёт в выписку'),
                  const SizedBox(height: 10),
                  Card(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _InfoRow(
                            label: 'Материалов на складе',
                            value: '${store.materials.length}',
                          ),
                          _InfoRow(
                            label: 'Изделий в каталоге',
                            value: '${store.products.length}',
                          ),
                          _InfoRow(
                            label: 'Операций за период',
                            value: '${records.length}',
                          ),
                          _InfoRow(
                            label: 'Себестоимость за период',
                            value: money(records.fold(0.0, (s, r) => s + r.cost)),
                          ),
                          const Divider(),
                          Text(
                            _excel
                                ? 'Excel: листы «Остатки склада», «Каталог и себестоимость», '
                                      '«История производства и списаний» с итоговыми суммами.'
                                : 'Word: заголовок, дата выписки, таблицы остатков, каталога, '
                                      'произведённых изделий, потраченных материалов и итоговая сумма.',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: _busy ? null : _createReport,
                    icon: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.file_download_outlined),
                    label: Text(_busy ? 'Формируем файл…' : 'Создать выписку'),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Файл сохраняется в системную папку «Загрузки» и сразу открывается окно «Поделиться».',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12),
                  ),
                ]),
              ),
            ),
          },
        ),
      ],
    ),
  );
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    ),
  );
}
