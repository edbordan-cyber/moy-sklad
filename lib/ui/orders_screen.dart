import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../models/order_item.dart';
import '../models/product.dart';
import '../theme.dart';
import '../utils.dart';
import 'product_detail_screen.dart';
import 'widgets.dart';

/// Экран заказов: «В заказе» (isShipping=false) или «На отправку» (isShipping=true).
/// Добавление/перемещение позиций НЕ списывает материалы со склада.
class OrdersScreen extends StatefulWidget {
  final bool isShipping;

  const OrdersScreen({super.key, required this.isShipping});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  final _nameController = TextEditingController();
  final _quantityController = TextEditingController(text: '1');
  final _noteController = TextEditingController();
  String? _selectedProductId;
  Product? _selectedProduct;

  @override
  void dispose() {
    _nameController.dispose();
    _quantityController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  List<OrderItem> get _items {
    final store = context.read<AppStore>();
    return widget.isShipping
        ? store.orderItemsInShipping
        : store.orderItemsInOrder;
  }

  String get _sectionTitle => widget.isShipping ? 'На отправку' : 'В заказе';

  Future<void> _addItem(AppStore store) async {
    final name = _nameController.text.trim();
    if (name.isEmpty && _selectedProduct == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Выберите изделие или введите название')),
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

    final item = OrderItem.create(
      name: _selectedProduct?.name ?? name,
      productId: _selectedProduct?.id,
      quantity: quantity,
      note: _noteController.text.trim(),
      isShipping: widget.isShipping,
    );
    await store.saveOrderItem(item);

    _nameController.clear();
    _quantityController.text = '1';
    _noteController.clear();
    setState(() {
      _selectedProduct = null;
      _selectedProductId = null;
    });

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Позиция добавлена в «$_sectionTitle»')),
    );
  }

  Future<void> _deleteItem(AppStore store, String id) async {
    final ok = await confirmAction(
      context,
      title: 'Удалить позицию?',
      message: 'Позиция будет удалена из «$_sectionTitle».',
    );
    if (!ok || !mounted) return;
    await store.deleteOrderItem(id);
  }

  Future<void> _moveItem(AppStore store, String id) async {
    final target = widget.isShipping ? 'В заказе' : 'На отправку';
    final ok = await confirmAction(
      context,
      title: 'Переместить в «$target»?',
      message: 'Позиция будет перенесена в другой раздел. Материалы со склада не списываются.',
      confirmLabel: 'Переместить',
      danger: false,
    );
    if (!ok || !mounted) return;
    if (widget.isShipping) {
      await store.moveOrderItemToOrder(id);
    } else {
      await store.moveOrderItemToShipping(id);
    }
  }

  Future<void> _togglePaid(AppStore store, String id, bool current) async {
    await store.toggleOrderItemPaid(id, !current);
  }

  Future<void> _pickProductFromCatalog(AppStore store) async {
    final result = await Navigator.push<String?>(
      context,
      MaterialPageRoute<String?>(
        builder: (_) => _ProductPickerScreen(store: store),
      ),
    );
    if (result == null || !mounted) return;
    final product = store.productById(result);
    if (product == null || !mounted) return;
    setState(() {
      _selectedProduct = product;
      _selectedProductId = product.id;
      _nameController.text = product.name;
    });
  }

  Widget _buildItemCard(OrderItem item, AppStore store) {
    final product = item.productId != null
        ? store.productById(item.productId!)
        : null;
    final isPaid = item.isPaid;
    return Card(
      color: AppThemeCard.color(
        AppThemeKind.values[store.settings.themeIndex %
            AppThemeKind.values.length],
      ),
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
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
                      if (product != null)
                        Text(
                          'Из каталога • Себест. ${money(product.cost)}',
                          style: const TextStyle(
                            color: Colors.white60,
                            fontSize: 12,
                          ),
                        ),
                      if (item.note.isNotEmpty)
                        Text(
                          item.note,
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 13,
                            fontStyle: FontStyle.italic,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                Column(
                  children: [
                    Text(
                      '${item.quantity} шт',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Переключатель статуса оплаты
                    GestureDetector(
                      onTap: () => _togglePaid(store, item.id, isPaid),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: isPaid
                              ? Colors.green.withValues(alpha: 0.2)
                              : Colors.red.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isPaid
                                ? Colors.greenAccent
                                : Colors.redAccent,
                            width: 1.5,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isPaid ? Icons.check_circle : Icons.pending,
                              size: 16,
                              color: isPaid
                                  ? Colors.greenAccent
                                  : Colors.redAccent,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isPaid ? 'Оплачено' : 'Не оплачено',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: isPaid
                                    ? Colors.greenAccent
                                    : Colors.redAccent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                TextButton.icon(
                  onPressed: () => _moveItem(store, item.id),
                  icon: Icon(
                    widget.isShipping
                        ? Icons.shopping_cart
                        : Icons.local_shipping,
                    size: 18,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  label: Text(
                    widget.isShipping ? 'В заказе' : 'На отправку',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(
                    Icons.delete_outline,
                    color: Colors.redAccent,
                  ),
                  tooltip: 'Удалить',
                  onPressed: () => _deleteItem(store, item.id),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_sectionTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle_outline),
            tooltip: 'Добавить позицию',
            onPressed: () => _showAddDialog(context.read<AppStore>()),
          ),
        ],
      ),
      body: Consumer<AppStore>(
        builder: (context, store, _) {
          final items = _items;
          if (items.isEmpty) {
            return EmptyState(
              icon: widget.isShipping
                  ? Icons.local_shipping
                  : Icons.shopping_cart,
              title: widget.isShipping
                  ? 'Ничего не отправляется'
                  : 'Нет позиций в заказе',
              subtitle: widget.isShipping
                  ? 'Переместите позиции из «В заказе» или создайте новые.'
                  : 'Добавьте первые позиции из каталога или вручную.',
              actionLabel: 'Добавить позицию',
              onAction: () => _showAddDialog(store),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 80),
            itemCount: items.length,
            itemBuilder: (context, index) =>
                _buildItemCard(items[index], store),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddDialog(context.read<AppStore>()),
        icon: const Icon(Icons.add),
        label: const Text('Добавить позицию'),
      ),
    );
  }

  void _showAddDialog(AppStore store) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AddOrderItemDialog(
        store: store,
        isShipping: widget.isShipping,
        onAdded: () {
          _nameController.clear();
          _quantityController.text = '1';
          _noteController.clear();
          setState(() {
            _selectedProduct = null;
            _selectedProductId = null;
          });
        },
      ),
    );
  }
}

/// Диалог добавления позиции заказа.
class _AddOrderItemDialog extends StatefulWidget {
  final AppStore store;
  final bool isShipping;
  final VoidCallback onAdded;

  const _AddOrderItemDialog({
    required this.store,
    required this.isShipping,
    required this.onAdded,
  });

  @override
  State<_AddOrderItemDialog> createState() => _AddOrderItemDialogState();
}

class _AddOrderItemDialogState extends State<_AddOrderItemDialog> {
  final _nameController = TextEditingController();
  final _quantityController = TextEditingController(text: '1');
  final _noteController = TextEditingController();
  String? _selectedProductId;
  Product? _selectedProduct;
  bool _busy = false;

  @override
  void dispose() {
    _nameController.dispose();
    _quantityController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final section = widget.isShipping ? 'На отправку' : 'В заказе';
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
            Text(
              'Добавить позицию в «$section»',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 18),
            ListTile(
              leading: const Icon(Icons.search),
              title: const Text('Выбрать из каталога изделий'),
              subtitle: const Text('Подбор готового изделия с названием'),
              trailing: _selectedProduct != null
                  ? Chip(
                      label: Text(_selectedProduct!.name),
                      onDeleted: () => setState(() {
                        _selectedProduct = null;
                        _selectedProductId = null;
                        _nameController.clear();
                      }),
                    )
                  : null,
              onTap: () async {
                final result = await Navigator.push<String?>(
                  context,
                  MaterialPageRoute<String?>(
                    builder: (_) => _ProductPickerScreen(store: widget.store),
                  ),
                );
                if (result == null || !mounted) return;
                final product = widget.store.productById(result);
                if (product == null || !mounted) return;
                setState(() {
                  _selectedProduct = product;
                  _selectedProductId = product.id;
                  _nameController.text = product.name;
                });
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Название позиции (вручную)',
                hintText: 'Например: Стол из дуба, 2 шт.',
              ),
              onChanged: (_) {
                if (_nameController.text.isNotEmpty) {
                  setState(() {
                    _selectedProduct = null;
                    _selectedProductId = null;
                  });
                }
              },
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
                SizedBox(
                  width: 100,
                  child: TextFormField(
                    controller: _noteController,
                    decoration: const InputDecoration(
                      labelText: 'Примечание',
                      hintText: 'Комментарий',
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
                    onPressed: _busy
                        ? null
                        : () async {
                            final name = _nameController.text.trim();
                            if (name.isEmpty && _selectedProduct == null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Выберите изделие или введите название',
                                  ),
                                ),
                              );
                              return;
                            }
                            final quantity =
                                int.tryParse(_quantityController.text.trim()) ??
                                0;
                            if (quantity <= 0) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Укажите количество больше нуля',
                                  ),
                                ),
                              );
                              return;
                            }
                            setState(() => _busy = true);
                            final item = OrderItem.create(
                              name: _selectedProduct?.name ?? name,
                              productId: _selectedProduct?.id,
                              quantity: quantity,
                              note: _noteController.text.trim(),
                              isShipping: widget.isShipping,
                            );
                            await widget.store.saveOrderItem(item);
                            if (!mounted) return;
                            setState(() => _busy = false);
                            Navigator.pop(context);
                            widget.onAdded();
                          },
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

/// Экран выбора изделия из каталога для добавления в заказ.
class _ProductPickerScreen extends StatelessWidget {
  final AppStore store;

  const _ProductPickerScreen({required this.store});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Выберите изделие')),
      body: Consumer<AppStore>(
        builder: (context, store, _) {
          final products = store.products;
          if (products.isEmpty) {
            return const EmptyState(
              icon: Icons.precision_manufacturing_outlined,
              title: 'Каталог пуст',
              subtitle: 'Сначала добавьте изделия в разделе «Каталог».',
            );
          }
          return ListView.builder(
            itemCount: products.length,
            itemBuilder: (context, index) {
              final product = products[index];
              return ListTile(
                leading: product.photos.isNotEmpty
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: StoredImage(fileName: product.photos.first),
                        ),
                      )
                    : const CircleAvatar(
                        child: Icon(Icons.inventory_2, size: 20),
                      ),
                title: Text(product.name),
                subtitle: Text(
                  'Себест. ${money(product.cost)} • Продажа ${money(product.salePrice)}',
                  style: const TextStyle(fontSize: 12, color: Colors.white60),
                ),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => Navigator.pop(context, product.id),
              );
            },
          );
        },
      ),
    );
  }
}
