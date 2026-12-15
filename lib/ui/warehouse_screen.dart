import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../models/material_item.dart';
import '../services/alert_controller.dart';
import '../utils.dart';
import 'material_editor_sheet.dart';
import 'widgets.dart';

class WarehouseScreen extends StatefulWidget {
  const WarehouseScreen({super.key});

  @override
  State<WarehouseScreen> createState() => _WarehouseScreenState();
}

class _WarehouseScreenState extends State<WarehouseScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _openEditor(AppStore store, MaterialItem? item) async {
    final saved = await showMaterialEditor(context, item);
    if (saved == null || !mounted) return;
    await store.saveMaterial(saved);
  }

  Future<void> _adjust(AppStore store, MaterialItem item, double delta) async {
    final amount = await showDialog<double?>(
      context: context,
      builder: (dialogContext) => _AdjustDialog(delta: delta, item: item),
    );
    if (amount == null || amount == 0 || !mounted) return;
    final settings = store.settings;
    final low = await store.adjustStock(item.id, delta > 0 ? amount : -amount);
    if (!mounted) return;
    if (delta < 0) {
      await AlertController.instance.showLowStock(low, settings);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Поступление: +${fmt(amount)} ${item.unit} — ${item.name}')),
      );
    }
  }

  Future<void> _checkLow(AppStore store) async {
    final names = store.lowStockMaterials.map((m) => m.name).toList();
    if (names.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Все позиции в норме — заканчивающихся материалов нет')),
      );
      return;
    }
    await AlertController.instance.showLowStock(names, store.settings);
  }

  Future<void> _delete(AppStore store, MaterialItem item) async {
    final ok = await confirmAction(
      context,
      title: 'Удалить материал?',
      message: '«${item.name}» будет удалён со склада.',
    );
    if (!ok || !mounted) return;
    try {
      await store.deleteMaterial(item.id);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Общий склад'),
          actions: [
            IconButton(
              tooltip: 'Проверить остатки',
              icon: const Icon(Icons.notifications_active_outlined),
              onPressed: () => _checkLow(context.read<AppStore>()),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _openEditor(context.read<AppStore>(), null),
          icon: const Icon(Icons.add),
          label: const Text('Добавить материал'),
        ),
        body: Consumer<AppStore>(
          builder: (context, store, _) {
            if (store.loading) return const Center(child: CircularProgressIndicator());
            if (store.error != null) {
              return EmptyState(
                icon: Icons.error_outline,
                title: 'Ошибка загрузки данных',
                subtitle: store.error,
              );
            }
            final query = _search.text.trim().toLowerCase();
            final items = store.materials
                .where((m) => query.isEmpty || m.name.toLowerCase().contains(query))
                .toList();

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      hintText: 'Поиск по материалам',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                ),
                if (store.lowStockMaterials.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF421A1E),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Критических позиций: ${store.lowStockMaterials.length}',
                              style: const TextStyle(color: Colors.white),
                            ),
                          ),
                          TextButton(
                            onPressed: () => _checkLow(store),
                            child: const Text('Подробнее'),
                          ),
                        ],
                      ),
                    ),
                  ),
                Expanded(
                  child: items.isEmpty
                      ? EmptyState(
                          icon: Icons.inventory_2_outlined,
                          title: query.isEmpty ? 'Склад пока пуст' : 'Ничего не найдено',
                          subtitle: query.isEmpty
                              ? 'Добавьте первый материал — трубы, отводы, фланцы, гайки и другое.'
                              : 'Попробуйте изменить запрос.',
                          actionLabel: query.isEmpty ? 'Добавить материал' : null,
                          onAction: query.isEmpty ? () => _openEditor(store, null) : null,
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                          itemCount: items.length,
                          itemBuilder: (context, index) => _MaterialCard(
                            item: items[index],
                            onPlus: () => _adjust(store, items[index], 1),
                            onMinus: () => _adjust(store, items[index], -1),
                            onEdit: () => _openEditor(store, items[index]),
                            onDelete: () => _delete(store, items[index]),
                          ),
                        ),
                ),
              ],
            );
          },
        ),
      );
}

class _MaterialCard extends StatelessWidget {
  final MaterialItem item;
  final VoidCallback onPlus;
  final VoidCallback onMinus;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _MaterialCard({
    required this.item,
    required this.onPlus,
    required this.onMinus,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final low = item.isLow;
    return Card(
      color: low ? const Color(0xFF3A171B) : AppThemeCard.color,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: low ? Colors.redAccent : Colors.transparent, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  low ? Icons.warning_amber_rounded : Icons.inventory_2_outlined,
                  color: low ? Colors.redAccent : Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.name,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(icon: const Icon(Icons.edit_outlined), tooltip: 'Изменить', onPressed: onEdit),
                IconButton(icon: const Icon(Icons.delete_outline), tooltip: 'Удалить', onPressed: onDelete),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                _ChipInfo(label: 'Остаток', value: '${fmt(item.stock)} ${item.unit}'),
                _ChipInfo(label: 'Цена', value: money(item.price)),
                _ChipInfo(label: 'Порог', value: '${fmt(item.minThreshold)} ${item.unit}'),
                _ChipInfo(label: 'Стоимость', value: money(item.stockValue)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onMinus,
                    icon: const Icon(Icons.remove),
                    label: const Text('Списать'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.redAccent,
                      side: const BorderSide(color: Colors.redAccent),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: onPlus,
                    icon: const Icon(Icons.add),
                    label: const Text('Пополнить'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ChipInfo extends StatelessWidget {
  final String label;
  final String value;

  const _ChipInfo({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(
          text: '$label: ',
          style: const TextStyle(color: Colors.white60, fontSize: 13),
          children: [
            TextSpan(text: value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

/// Небольшой локальный класс, чтобы не тянуть тему в карточку.
abstract final class AppThemeCard {
  static const Color color = Color(0xFF172126);
}

class _AdjustDialog extends StatefulWidget {
  final double delta;
  final MaterialItem item;

  const _AdjustDialog({required this.delta, required this.item});

  @override
  State<_AdjustDialog> createState() => _AdjustDialogState();
}

class _AdjustDialogState extends State<_AdjustDialog> {
  late final TextEditingController _amount;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(text: '1');
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.delta > 0 ? 'Пополнение' : 'Списание'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${widget.item.name} — текущий остаток ${fmt(widget.item.stock)} ${widget.item.unit}'),
            const SizedBox(height: 12),
            NumberField(
              controller: _amount,
              label: 'Количество',
              suffix: widget.item.unit,
              autofocus: true,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [1, 5, 10].map(
                (value) => ActionChip(
                  label: Text('${widget.delta > 0 ? '+' : '−'}$value'),
                  onPressed: () => _amount.text = value.toString(),
                ),
              ).toList(),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
          FilledButton(
            onPressed: () {
              final value = parseDouble(_amount.text);
              if (value == null || value <= 0) return;
              Navigator.pop(context, value);
            },
            child: Text(widget.delta > 0 ? 'Пополнить' : 'Списать'),
          ),
        ],
      );
}
