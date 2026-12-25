import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../models/production_record.dart';
import '../utils.dart';
import '../theme.dart';
import 'widgets.dart';

/// Палитра бейджей категорий истории (по хэшу названия изделия).
const List<Color> _badgeColors = [
  Color(0xFF00BFA5),
  Color(0xFF3B82F6),
  Color(0xFFF59E0B),
  Color(0xFFF43F5E),
  Color(0xFF8B7CF6),
  Color(0xFF22C55E),
  Color(0xFF06B6D4),
  Color(0xFFF97316),
];

Color _badgeColorFor(String name) {
  var hash = 0;
  for (final unit in name.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return _badgeColors[hash % _badgeColors.length];
}

/// История операций: сводки по категориям, структурированные карточки,
/// удаление записей с возможностью возврата на склад, режим обновления.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<ProductionRecord>? _snapshot;

  bool _autoRefresh(AppStore store) => store.settings.historyAutoRefresh;

  List<ProductionRecord> _visible(AppStore store) {
    if (_autoRefresh(store)) return store.records;
    return _snapshot ?? store.records;
  }

  Future<void> _setAuto(AppStore store, bool auto) async {
    if (!auto) _snapshot = List<ProductionRecord>.from(store.records);
    setState(() {});
    await store.updateSettings(
      store.settings.copyWith(historyAutoRefresh: auto),
    );
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _refresh(AppStore store) async {
    await store.reload();
    if (!mounted) return;
    setState(() => _snapshot = List<ProductionRecord>.from(store.records));
  }

  Future<void> _deleteRecord(AppStore store, ProductionRecord record) async {
    var restore = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Удалить запись истории?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '«${record.productName}» × ${record.quantity} '
                'от ${dateTimeFullStr(record.createdAt)} будет удалена без возможности восстановления.',
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Вернуть списанные материалы на склад'),
                subtitle: const Text(
                  'Остатки материалов будут увеличены обратно, а готовый запас изделия уменьшен.',
                ),
                value: restore,
                onChanged: (v) => setDlg(() => restore = v ?? false),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Удалить'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    await store.deleteRecord(record.id, restoreStock: restore);
    if (!_autoRefresh(store) && mounted) {
      setState(() => _snapshot = List<ProductionRecord>.from(store.records));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: false,
            floating: true,
            snap: true,
            title: const Text('История операций'),
            actions: [
              Consumer<AppStore>(
                builder: (context, store, _) => IconButton(
                  tooltip: 'Обновить список',
                  icon: const Icon(Icons.refresh),
                  onPressed: () => _refresh(store),
                ),
              ),
            ],
          ),
          Consumer<AppStore>(
            builder: (context, store, _) {
              if (store.loading) {
                return const SliverToBoxAdapter(
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final records = _visible(store);
              final auto = _autoRefresh(store);

              final summary = _buildSummary(store, records);

              return SliverMainAxisGroup(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        Row(
                          children: [
                            SegmentedButton<bool>(
                              segments: const [
                                ButtonSegment(
                                  value: true,
                                  icon: Icon(Icons.bolt_outlined, size: 18),
                                  label: Text('Мгновенно'),
                                ),
                                ButtonSegment(
                                  value: false,
                                  icon: Icon(Icons.touch_app_outlined, size: 18),
                                  label: Text('Вручную'),
                                ),
                              ],
                              selected: {auto},
                              onSelectionChanged: (values) =>
                                  _setAuto(store, values.first),
                            ),
                          ],
                        ),
                        Text(
                          auto
                              ? 'Список обновляется автоматически при любых действиях'
                              : 'Ручной режим: нажмите ⟳ или потяните список вниз',
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).colorScheme.onSurface
                                .withValues(alpha: 0.55),
                          ),
                        ),
                        summary,
                      ]),
                    ),
                  ),
                  if (records.isEmpty)
                    SliverToBoxAdapter(
                      child: const EmptyState(
                        icon: Icons.history,
                        title: 'Операций пока нет',
                        subtitle: 'Здесь появятся факты производства и списания материалов.',
                      ),
                    )
                  else
                    SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => _RecordTile(
                          record: records[index],
                          onDelete: () =>
                              _deleteRecord(store, records[index]),
                        ),
                        childCount: records.length,
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  /// Агрегированные сводки по категориям (изделиям): число операций,
  /// общее количество и общая стоимость.
  Widget _buildSummary(AppStore store, List<ProductionRecord> records) {
    if (records.isEmpty) return const SizedBox.shrink();
    final byProduct = <String, ({int ops, int qty, double cost})>{};
    for (final r in records) {
      final prev = byProduct[r.productName];
      byProduct[r.productName] = (
        ops: (prev?.ops ?? 0) + 1,
        qty: (prev?.qty ?? 0) + r.quantity,
        cost: (prev?.cost ?? 0) + r.cost,
      );
    }
    final totalCost = records.fold(0.0, (s, r) => s + r.cost);
    final totalSale = records.fold(0.0, (s, r) => s + r.salePrice);
    final totalProfit = totalSale - totalCost;

    final entries = byProduct.entries.toList()
      ..sort((a, b) => b.value.cost.compareTo(a.value.cost));

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _Summary(text: 'Себестоимость', value: money(totalCost)),
                  _Summary(text: 'Продажи', value: money(totalSale)),
                  _Summary(
                    text: 'Прибыль',
                    value: money(totalProfit),
                    color: totalProfit >= 0
                        ? Theme.of(context).colorScheme.success
                        : Theme.of(context).colorScheme.danger,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 34,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: entries.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final e = entries[index];
                final color = _badgeColorFor(e.key);
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: color.withValues(alpha: 0.6)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${e.key}: ${e.value.ops} оп. • ${e.value.qty} шт • ${money(e.value.cost)}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  final String text;
  final String value;
  final Color? color;

  const _Summary({required this.text, required this.value, this.color});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        text,
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
        ),
      ),
      const SizedBox(height: 4),
      Text(
        value,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          color: color ?? Theme.of(context).colorScheme.onSurface,
        ),
      ),
    ],
  );
}

class _RecordTile extends StatelessWidget {
  final ProductionRecord record;
  final VoidCallback onDelete;

  const _RecordTile({required this.record, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final badge = _badgeColorFor(record.productName);
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: ExpansionTile(
        iconColor: scheme.primary,
        collapsedIconColor: scheme.onSurface.withValues(alpha: 0.6),
        leading: Container(
          width: 42,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: badge.withValues(alpha: 0.18),
            shape: BoxShape.circle,
            border: Border.all(color: badge.withValues(alpha: 0.7)),
          ),
          child: Text(
            '${record.quantity}',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: badge,
              fontSize: 15,
            ),
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                record.productName,
                style: const TextStyle(fontWeight: FontWeight.w700),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline, size: 20),
              color: Theme.of(context).colorScheme.danger,
              tooltip: 'Удалить запись',
              onPressed: onDelete,
            ),
          ],
        ),
        subtitle: Text(
          '${dateTimeFullStr(record.createdAt)}  •  '
          'Себест. ${money(record.cost)}  •  '
          'Прибыль ${money(record.profit)}',
          style: TextStyle(
            fontSize: 12,
            color: scheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
        children: [
          if (record.items.isEmpty)
            Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Материалы не списаны',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            )
          else
            ...record.items.map(
              (item) => ListTile(
                dense: true,
                leading: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: _badgeColorFor(item.materialName),
                    shape: BoxShape.circle,
                  ),
                ),
                title: Text(item.materialName),
                subtitle: Text(
                  'Списано: ${fmt(item.quantity)} ${item.unit} '
                  '× ${money(item.price)}',
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: Text(money(item.amount)),
              ),
            ),
        ],
      ),
    );
  }
}
