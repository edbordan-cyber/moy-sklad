import 'dart:ui';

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

  /// Контекстное меню карточки позиции при долгом нажатии:
  /// Переместить вверх / вниз (блокировано по краям списка) и Удалить из отгрузки.
  void _showOrderItemMenu(BuildContext context, AppStore store, OrderItem item,
      int index, int total) {
    final canMoveUp = index > 0;
    final canMoveDown = index < total - 1;
    showGeneralDialog<OrderItem?>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Действия с позицией',
      barrierColor: Colors.black38,
      transitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        final scheme = Theme.of(dialogContext).colorScheme;

        Widget menuItem(
          IconData icon,
          String text, {
          bool enabled = true,
          Color? color,
          VoidCallback? onTap,
        }) {
          final foreground = color ?? scheme.onSurface;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: enabled && onTap != null ? () => onTap() : null,
                child: Opacity(
                  opacity: enabled ? 1 : 0.38,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    child: Row(
                      children: [
                        Icon(icon, size: 21, color: foreground),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            text,
                            style: TextStyle(
                              color: foreground,
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        return BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 7, sigmaY: 7),
          child: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Material(
                  color: scheme.surface.withValues(alpha: 0.94),
                  elevation: 16,
                  shadowColor: Colors.black54,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(color: scheme.outlineVariant),
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          menuItem(
                            Icons.keyboard_arrow_up_rounded,
                            'Переместить вверх',
                            enabled: canMoveUp,
                            onTap: () {
                              Navigator.pop(dialogContext);
                              store.moveOrderItem(item.id, -1);
                            },
                          ),
                          menuItem(
                            Icons.keyboard_arrow_down_rounded,
                            'Переместить вниз',
                            enabled: canMoveDown,
                            onTap: () {
                              Navigator.pop(dialogContext);
                              store.moveOrderItem(item.id, 1);
                            },
                          ),
                          Divider(height: 10, color: scheme.outlineVariant),
                          menuItem(
                            Icons.delete_outline_rounded,
                            'Удалить из отгрузки',
                            color: scheme.danger,
                            onTap: () {
                              Navigator.pop(dialogContext);
                              _delete(context, store, item);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1).animate(curved),
            child: child,
          ),
        );
      },
    );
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

  Widget _itemCard(BuildContext context, AppStore store, OrderItem item,
      int index, int total) {
    final source = item.productId != null
        ? 'Из каталога'
        : item.materialId != null
        ? 'Со склада'
        : 'Вручную';
    final (photoFileName, photoFolder) = _itemPhoto(item, store);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: () => _showOrderItemMenu(context, store, item, index, total),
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
          final paid = items.where((o) => o.payStatus == kPayPaid).length;
          return CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: false,
                floating: true,
                snap: true,
                title: const Text('Готово к отгрузке'),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: [
                      const Icon(Icons.local_shipping_outlined, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Позиций: ${items.length} • Оплачено: $paid • '
                          'Не оплачено: $unpaid • Частично: $partial',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) =>
                        _itemCard(context, store, items[index], index, items.length),
                    childCount: items.length,
                  ),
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
  String article,
  double stock,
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
          store: store,
          canSort: true,
          canSearch: true,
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
                  article: p.article,
                  stock: p.stock,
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
          store: store,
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
                  article: '',
                  stock: m.stock,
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
class _SourcePickerScreen extends StatefulWidget {
  final String title;
  final String emptyText;
  final List<_SourceEntry> entries;
  final AppStore store;
  final bool canSort;
  final bool canSearch;

  const _SourcePickerScreen({
    required this.title,
    required this.emptyText,
    required this.entries,
    required this.store,
    this.canSort = false,
    this.canSearch = false,
  });

  @override
  State<_SourcePickerScreen> createState() => _SourcePickerScreenState();
}

class _SourcePickerScreenState extends State<_SourcePickerScreen> {
  late int _sortMode;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _sortMode = widget.store.settings.orderPickerSort;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Возвращает копию списка, отсортированную по выбранному режиму.
  List<_SourceEntry> _sorted(List<_SourceEntry> entries) {
    final list = List<_SourceEntry>.from(entries);
    final high = '\uFFFF'; // пустые артикулы в конец при возрастании
    switch (_sortMode) {
      case 0: // Название (А → Я)
        list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        break;
      case 1: // Название (Я → А)
        list.sort((a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()));
        break;
      case 2: // Артикул (возрастание)
        list.sort((a, b) {
          final aa = a.article.isEmpty ? high : a.article;
          final bb = b.article.isEmpty ? high : b.article;
          return aa.compareTo(bb);
        });
        break;
      case 3: // Артикул (убывание)
        list.sort((a, b) {
          final aa = a.article.isEmpty ? '' : a.article;
          final bb = b.article.isEmpty ? '' : b.article;
          return bb.compareTo(aa);
        });
        break;
      case 4: // Наличие (запас > 0 сначала)
        list.sort((a, b) {
          final ha = a.stock > 0 ? 0 : 1;
          final hb = b.stock > 0 ? 0 : 1;
          if (ha != hb) return ha.compareTo(hb);
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
        break;
    }
    return list;
  }

  /// Фильтрация записей по поисковому запросу:
  /// ищет по названию и артикулу, без учёта регистра;
  /// несколько слов через пробел — все должны совпадать (AND).
  /// Поиск по цифрам артикула работает без символа # (например «136» → «Арт. 136»).
  List<_SourceEntry> _filtered(List<_SourceEntry> entries) {
    final query = _searchController.text.trim();
    if (query.isEmpty) return entries;
    final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return entries;
    return entries.where((e) {
      final haystack = '${e.name} ${e.article}'.toLowerCase();
      return words.every((w) => haystack.contains(w));
    }).toList();
  }

  bool get _hasQuery => _searchController.text.trim().isNotEmpty;

  String _sortLabel(int mode) => switch (mode) {
        0 => 'По названию (А → Я)',
        1 => 'По названию (Я → А)',
        2 => 'По артикулу (возрастание)',
        3 => 'По артикулу (убывание)',
        4 => 'По наличию (сначала в наличии)',
        _ => 'По умолчанию',
      };

  Future<void> _pickSortMode() async {
    final selected = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        final scheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          title: const Text('Сортировка изделий'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(5, (i) {
              final selected = i == _sortMode;
              return ListTile(
                leading: Icon(
                  Icons.radio_button_checked,
                  color: selected ? scheme.primary : null,
                  size: 20,
                ),
                title: Text(
                  _sortLabel(i),
                  style: TextStyle(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.normal,
                  ),
                ),
                onTap: () => Navigator.pop(dialogContext, i),
              );
            }),
          ),
        );
      },
    );
    if (selected == null || selected == _sortMode) return;
    setState(() => _sortMode = selected);
    await widget.store.updateSettings(
      widget.store.settings.copyWith(orderPickerSort: selected),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered(widget.entries);
    final sorted = _sorted(filtered);
    final scheme = Theme.of(context).colorScheme;
    final hasQuery = _hasQuery;

    Widget listContent() {
      if (sorted.isEmpty) {
        if (hasQuery) {
          return const Center(
            child: Text(
              'Ничего не найдено',
              style: TextStyle(fontSize: 16, color: Colors.grey),
            ),
          );
        }
        return EmptyState(icon: Icons.search_off, title: widget.emptyText, subtitle: '');
      }
      return ListView.builder(
        itemCount: sorted.length,
        itemBuilder: (context, index) {
          final e = sorted[index];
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
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => Navigator.pop(context, e),
          );
        },
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (widget.canSort)
            IconButton(
              icon: const Icon(Icons.sort),
              tooltip: 'Сортировка',
              onPressed: _pickSortMode,
            ),
        ],
      ),
      body: Column(
        children: [
          if (widget.canSearch)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Поиск по названию или артикулу...',
                  hintStyle: TextStyle(
                    fontSize: 14,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: hasQuery
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 20),
                          tooltip: 'Очистить',
                          onPressed: () {
                            _searchController.clear();
                            setState(() {});
                          },
                        )
                      : null,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                  filled: true,
                  fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: scheme.primary),
                  ),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
          Expanded(
            child: listContent(),
          ),
        ],
      ),
    );
  }
}
