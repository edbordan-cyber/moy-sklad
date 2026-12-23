import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../models/order_item.dart';
import '../services/photo_service.dart';
import '../utils.dart';
import '../theme.dart';
import 'widgets.dart';

/// Раздел «Готово к отгрузке» (Ready for shipment).
/// Позиции добавляются из каталога, со склада или вручную и не списывают
/// материалы: списание работает только вручную на складе/в производстве.
class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key});

  Future<void> _delete(
    BuildContext context,
    AppStore store,
    OrderItem item,
  ) async {
    final ok = await confirmAction(
      context,
      title: 'Удалить позицию?',
      message: '«${item.name}» будет удалена из раздела отгрузки.',
    );
    if (!ok) return;
    await store.deleteOrderItem(item.id);
  }

  Color _payColor(BuildContext context, String status) => switch (status) {
    kPayPaid => Theme.of(context).colorScheme.success,
    kPayPartial => Theme.of(context).colorScheme.warning,
    _ => Theme.of(context).colorScheme.danger,
  };

  String _payLabel(String status) => switch (status) {
    kPayPaid => 'Оплачено',
    kPayPartial => 'Частично',
    _ => 'Не оплачено',
  };

  IconData _payIcon(String status) => switch (status) {
    kPayPaid => Icons.check_circle,
    kPayPartial => Icons.timelapse,
    _ => Icons.pending,
  };

  Color _availColor(BuildContext context, String status) => switch (status) {
    kAvailInStock => Theme.of(context).colorScheme.success,
    kAvailInProduction => Theme.of(context).colorScheme.info,
    _ => Colors.grey,
  };

  String _availLabel(String status) => switch (status) {
    kAvailInStock => 'В наличии',
    kAvailInProduction => 'В производстве',
    _ => 'Ожидает',
  };

  IconData _availIcon(String status) => switch (status) {
    kAvailInStock => Icons.inventory_2,
    kAvailInProduction => Icons.precision_manufacturing,
    _ => Icons.schedule,
  };

  Widget _statusChip({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    required String tooltip,
  }) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color, width: 1.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _itemCard(BuildContext context, AppStore store, OrderItem item) {
    final source = item.productId != null
        ? 'Из каталога'
        : item.materialId != null
        ? 'Со склада'
        : 'Вручную';
    final (photoFileName, photoFolder) = _itemPhoto(item, store);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: () => _delete(context, store, item),
      child: Card(
        margin: const EdgeInsets.symmetric(vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _itemThumbnail(context, photoFileName, photoFolder),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '$source • ${dateTimeStr(item.createdAt)}',
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (item.note.isNotEmpty)
                          Text(
                            item.note,
                            style: TextStyle(
                              fontSize: 13,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                              fontStyle: FontStyle.italic,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                  Text(
                    '${item.quantity} шт',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _statusChip(
                    icon: _payIcon(item.payStatus),
                    label: _payLabel(item.payStatus),
                    color: _payColor(context, item.payStatus),
                    tooltip: 'Статус оплаты — нажмите, чтобы изменить',
                    onTap: () => store.cycleOrderPayStatus(item.id),
                  ),
                  const SizedBox(width: 8),
                  _statusChip(
                    icon: _availIcon(item.availStatus),
                    label: _availLabel(item.availStatus),
                    color: _availColor(context, item.availStatus),
                    tooltip: 'Статус наличия — нажмите, чтобы изменить',
                    onTap: () => store.cycleOrderAvailStatus(item.id),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: Icon(
                      Icons.delete_outline,
                      color: Theme.of(context).colorScheme.danger,
                    ),
                    tooltip: 'Удалить',
                    onPressed: () => _delete(context, store, item),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Имя файла фото и папка хранилища для позиции: фото изделия (product_photos)
  /// или материала (material_photos). Возвращает (null, ...) если фото нет.
  (String?, String) _itemPhoto(OrderItem item, AppStore store) {
    if (item.productId != null) {
      for (final p in store.products) {
        if (p.id == item.productId && p.photos.isNotEmpty) {
          return (p.photos.first, PhotoService.photosDirName);
        }
      }
    } else if (item.materialId != null) {
      for (final m in store.materials) {
        if (m.id == item.materialId && m.photos.isNotEmpty) {
          return (m.photos.first, PhotoService.materialPhotosDirName);
        }
      }
    }
    return (null, PhotoService.photosDirName);
  }

  /// Компактная миниатюра 56×56 со скруглением 8 px и BoxFit.cover.
  /// Если фото нет — иконка-заглушка того же размера вместо серого блока.
  Widget _itemThumbnail(BuildContext context, String? fileName, String folder) {
    final stub = Container(
      width: 56,
      height: 56,
      alignment: Alignment.center,
      child: Icon(
        Icons.image_outlined,
        size: 26,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
    if (fileName == null) return stub;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox.fromSize(
        size: const Size(56, 56),
        child: StoredImage(
          fileName: fileName,
          fit: BoxFit.cover,
          folder: folder,
          placeholder: stub,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Готово к отгрузке')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAdd(context),
        icon: const Icon(Icons.add),
        label: const Text('Добавить позицию'),
      ),
      body: Consumer<AppStore>(
        builder: (context, store, _) {
          if (store.loading) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = store.orderItemsInShipping;
          if (items.isEmpty) {
            return EmptyState(
              icon: Icons.local_shipping_outlined,
              title: 'Пока ничего не отправляется',
              subtitle: 'Добавьте готовое изделие или позицию со склада, либо введите название вручную.',
              actionLabel: 'Добавить позицию',
              onAction: () => _showAdd(context),
            );
          }
          final unpaid = items.where((o) => o.payStatus == kPayUnpaid).length;
          final partial = items.where((o) => o.payStatus == kPayPartial).length;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(
                  children: [
                    const Icon(Icons.local_shipping_outlined, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Позиций: ${items.length} • Не оплачено: $unpaid • Частично: $partial',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                  itemCount: items.length,
                  itemBuilder: (context, index) =>
                      _itemCard(context, store, items[index]),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showAdd(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _AddOrderItemSheet(),
    );
  }
}

/// Источник позиции для выбора: название, подпись, ссылки, тег и фото для миниатюры.
typedef _SourceEntry = ({
  String name,
  String subtitle,
  String? productId,
  String? materialId,
  String tag,
  String? photoFileName,
  String? photoFolder,
});

class _AddOrderItemSheet extends StatefulWidget {
  const _AddOrderItemSheet();

  @override
  State<_AddOrderItemSheet> createState() => _AddOrderItemSheetState();
}

class _AddOrderItemSheetState extends State<_AddOrderItemSheet> {
  final _nameController = TextEditingController();
  final _quantityController = TextEditingController(text: '1');
  final _noteController = TextEditingController();
  String? _productId;
  String? _materialId;
  String _sourceTag = '';
  bool _busy = false;

  @override
  void dispose() {
    _nameController.dispose();
    _quantityController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _applySource(AppStore store, _SourceEntry entry) {
    setState(() {
      _productId = entry.productId;
      _materialId = entry.materialId;
      _sourceTag = entry.tag;
      _nameController.text = entry.name;
      // Автозаполнение тегов: если включено и примечание пусто — подставляем тег источника.
      if (store.settings.autoFillCompatibility &&
          _noteController.text.trim().isEmpty &&
          entry.tag.isNotEmpty) {
        _noteController.text = entry.tag;
      }
    });
  }

  Future<void> _pickFromCatalog(AppStore store) async {
    final entry = await Navigator.push<_SourceEntry?>(
      context,
      MaterialPageRoute<_SourceEntry?>(
        builder: (_) => _SourcePickerScreen(
          title: 'Изделия каталога',
          emptyText: 'Каталог пуст. Сначала добавьте изделия.',
          entries: store.products
              .map(
                (p) => (
                  name: p.name,
                  subtitle: [
                    if (p.article.isNotEmpty) 'Арт. ${p.article}',
                    'Обычная цена ${money(p.effectiveRegularPrice)}',
                    'Запас ${fmt(p.stock)} шт',
                  ].join(' • '),
                  productId: p.id,
                  materialId: null,
                  tag: p.article.isEmpty ? '' : 'Арт. ${p.article}',
                  photoFileName: p.photos.isNotEmpty ? p.photos.first : null,
                  photoFolder: PhotoService.photosDirName,
                ),
              )
              .toList(),
        ),
      ),
    );
    if (entry == null || !mounted) return;
    _applySource(store, entry);
  }

  Future<void> _pickFromWarehouse(AppStore store) async {
    final entry = await Navigator.push<_SourceEntry?>(
      context,
      MaterialPageRoute<_SourceEntry?>(
        builder: (_) => _SourcePickerScreen(
          title: 'Склад материалов',
          emptyText: 'Склад материалов пуст. Сначала добавьте материалы.',
          entries: store.materials
              .map(
                (m) => (
                  name: m.name,
                  subtitle:
                      'Остаток ${fmt(m.stock)} ${m.unit} • ${money(m.price)}',
                  productId: null,
                  materialId: m.id,
                  tag: '',
                  photoFileName: m.photos.isNotEmpty ? m.photos.first : null,
                  photoFolder: PhotoService.materialPhotosDirName,
                ),
              )
              .toList(),
        ),
      ),
    );
    if (entry == null || !mounted) return;
    _applySource(store, entry);
  }

  Future<void> _save(AppStore store) async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Выберите позицию или введите название')),
      );
      return;
    }
    final quantity = int.tryParse(_quantityController.text.trim()) ?? 0;
    if (quantity <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Укажите количество больше нуля')),
      );
      return;
    }
    setState(() => _busy = true);
    final item = OrderItem.create(
      name: name,
      productId: _productId,
      materialId: _materialId,
      quantity: quantity,
      note: _noteController.text.trim(),
      isShipping: true,
    );
    await store.saveOrderItem(item);
    if (!mounted) return;
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Позиция добавлена в «Готово к отгрузке»')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Добавить позицию',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Позиция не списывает материалы со склада.',
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickFromCatalog(store),
                    icon: const Icon(Icons.precision_manufacturing_outlined),
                    label: const Text('Из каталога'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickFromWarehouse(store),
                    icon: const Icon(Icons.inventory_2_outlined),
                    label: const Text('Со склада'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Название позиции',
                hintText: 'Выберите выше или введите вручную',
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _quantityController,
                    decoration: const InputDecoration(labelText: 'Количество'),
                    keyboardType: TextInputType.number,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _noteController,
                    decoration: const InputDecoration(
                      labelText: 'Примечание',
                      hintText: 'Комментарий / тег',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Отмена'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _busy ? null : () => _save(store),
                    icon: _busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.add),
                    label: const Text('Добавить'),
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

/// Экран выбора источника позиции (каталог или склад).
class _SourcePickerScreen extends StatelessWidget {
  final String title;
  final String emptyText;
  final List<_SourceEntry> entries;

  const _SourcePickerScreen({
    required this.title,
    required this.emptyText,
    required this.entries,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: entries.isEmpty
          ? EmptyState(icon: Icons.search_off, title: emptyText, subtitle: '')
          : ListView.builder(
              itemCount: entries.length,
              itemBuilder: (context, index) {
                final e = entries[index];
                return ListTile(
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox.fromSize(
                      size: const Size(56, 56),
                      child: e.photoFileName == null
                          ? Container(
                              width: 56,
                              height: 56,
                              alignment: Alignment.center,
                              child: Icon(
                                Icons.image_outlined,
                                size: 26,
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                            )
                          : StoredImage(
                              fileName: e.photoFileName!,
                              fit: BoxFit.cover,
                              folder: e.photoFolder ?? PhotoService.photosDirName,
                            ),
                    ),
                  ),
                  title: Text(e.name),
                  subtitle: Text(
                    e.subtitle,
                    style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () => Navigator.pop(context, e),
                );
              },
            ),
    );
  }
}
