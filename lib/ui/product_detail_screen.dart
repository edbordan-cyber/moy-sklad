import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../models/product.dart';
import '../models/product_category.dart';
import '../services/alert_controller.dart';
import '../utils.dart';
import '../theme.dart';
import 'photo_carousel.dart';
import 'product_editor_screen.dart';
import 'product_helpers.dart';
import 'widgets.dart';

class ProductDetailScreen extends StatefulWidget {
  final String productId;

  const ProductDetailScreen({super.key, required this.productId});

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  final _quantity = TextEditingController(text: '1');

  @override
  void dispose() {
    _quantity.dispose();
    super.dispose();
  }

  Future<void> _edit(AppStore store, Product product) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => ProductEditorScreen(product: product),
      ),
    );
    if (saved == true && mounted) await store.reload();
  }

  Future<void> _delete(AppStore store, Product product) async {
    final ok = await confirmAction(
      context,
      title: 'Удалить изделие?',
      message:
          '«${product.name}» и все его фотографии будут удалены. История операций останется.',
    );
    if (!ok || !mounted) return;
    await store.deleteProduct(product);
    if (!mounted) return;
    Navigator.pop(context);
  }

  Future<void> _produce(AppStore store, Product product) async {
    final quantity = int.tryParse(_quantity.text.trim()) ?? 0;
    if (quantity <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Укажите количество больше нуля')),
      );
      return;
    }

    final shortages = findShortages(product, store, quantity: quantity);
    if (shortages.isNotEmpty) {
      final proceed = await confirmAction(
        context,
        title: 'Нехватка материалов',
        message: shortages
            .map(
              (s) =>
                  '${s.materialName}: нужно ${fmt(s.needed)} ${s.unit}, есть ${fmt(s.available)} ${s.unit}',
            )
            .join('\n'),
        confirmLabel: 'Всё равно произвести',
        danger: false,
      );
      if (!proceed || !mounted) return;
    }

    final settings = store.settings;
    final result = await store.produce(product, quantity);
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Произведено: ${result.record.quantity} × ${product.name}. '
          'Себестоимость ${money(result.record.cost)}',
        ),
      ),
    );
    await AlertController.instance.showLowStock(result.lowStockNames, settings);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: NestedScrollView(
      headerSliverBuilder: (context, innerBoxIsScrolled) {
        return [
          SliverAppBar(
            pinned: false,
            floating: true,
            snap: true,
            title: const Text('Изделие'),
            actions: [
              Consumer<AppStore>(
                builder: (context, store, _) {
                  final product = store.productById(widget.productId);
                  if (product == null) return const SizedBox.shrink();
                  return Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit_outlined),
                        tooltip: 'Редактировать',
                        onPressed: () => _edit(store, product),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'Удалить',
                        onPressed: () => _delete(store, product),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ];
      },
      body: Consumer<AppStore>(
      builder: (context, store, _) {
        final product = store.productById(widget.productId);
        if (product == null) {
          return const EmptyState(
            icon: Icons.broken_image_outlined,
            title: 'Изделие не найдено',
            subtitle: 'Возможно, оно было удалено.',
          );
        }
        final shortages = findShortages(product, store);

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PhotoCarousel(photos: product.photos, height: 240),
              const SizedBox(height: 20),
              Text(
                product.name,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (product.article.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary
                            .withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'Артикул: ${product.article}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
                ),
              if (product.description.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  product.description,
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ],
              const SizedBox(height: 20),
              const SectionTitle('Калькуляция'),
              const SizedBox(height: 10),
              if (product.components.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'Компоненты не добавлены',
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                )
              else
                Card(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: Column(
                    children: product.components.map((component) {
                      final material = store.materialById(component.materialId);
                      final price = material?.price ?? component.price;
                      final short =
                          material != null &&
                          component.quantity > material.stock;
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: short
                              ? Colors.red.withValues(alpha: 0.2)
                              : null,
                          child: Icon(
                            short
                                ? Icons.warning_amber_rounded
                                : Icons.layers_outlined,
                            color: short ? Theme.of(context).colorScheme.danger : null,
                          ),
                        ),
                        title: Text(material?.name ?? component.materialName),
                        subtitle: Text(
                          '${fmt(component.quantity)} ${component.unit} × ${money(price)}'
                          '${short ? '  •  на складе ${fmt(material!.stock)} ${material.unit}' : ''}',
                          style: TextStyle(
                            color: short ? Theme.of(context).colorScheme.danger : Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        trailing: Text(money(component.quantity * price)),
                      );
                    }).toList(),
                  ),
                ),
              if (shortages.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Нехватка на складе:\n'
                    '${shortages.map((s) => '• ${s.materialName}: нужно ${fmt(s.needed)} ${s.unit}, есть ${fmt(s.available)} ${s.unit}').join('\n')}',
                    style: TextStyle(color: Theme.of(context).colorScheme.danger),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              const SectionTitle('Совместимость'),
              const SizedBox(height: 10),
              Builder(
                builder: (context) {
                  final compatCats = product.compatibleCategoryIds
                      .map((id) => store.productCategoryById(id))
                      .whereType<ProductCategory>()
                      .toList();
                  final tags = parseTags(product.compatibilityTags);
                  if (compatCats.isEmpty && tags.isEmpty) {
                    return Text(
                      'Не указано',
                      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                    );
                  }
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ...compatCats.map(
                        (cat) => ActionChip(
                          avatar: const Icon(Icons.folder_outlined, size: 18),
                          label: Text(cat.name),
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => _CompatibilityFolderScreen(
                                  categoryId: cat.id,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      ...tags.map(
                        (tag) => Chip(
                          avatar: const Icon(Icons.sell_outlined, size: 18),
                          label: Text(tag),
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 20),
              const SectionTitle('Финансы'),
              const SizedBox(height: 10),
              Card(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      _MoneyRow(
                        label: 'Себестоимость',
                        value: money(product.cost),
                      ),
                      _MoneyRow(
                        label: 'Остаток (Изделия)',
                        value:
                            '${fmt(product.stock)} шт • мин. ${fmt(product.minStock)}',
                        color: product.isLowFinished ? Theme.of(context).colorScheme.danger : null,
                      ),
                      if (product.regularPrice != null || product.salePrice > 0)
                        _MoneyRow(
                          label: 'Обычная цена',
                          value: money(product.effectiveRegularPrice),
                        ),
                      if (product.wholesalePrice != null)
                        _MoneyRow(
                          label: 'Оптовая цена',
                          value: money(product.wholesalePrice!),
                        ),
                      const Divider(),
                      _MoneyRow(
                        label: 'Минимальный запас',
                        value: '${fmt(product.minStock)} шт',
                        color: product.isLowFinished ? Theme.of(context).colorScheme.danger : null,
                      ),
                      const Divider(),
                      _MoneyRow(
                        label: 'Чистая прибыль',
                        value: money(product.profit),
                        color: product.profit >= 0
                            ? Theme.of(context).colorScheme.success
                            : Theme.of(context).colorScheme.danger,
                        bold: true,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              if (product.compatibleCategoryIds.isNotEmpty) ...[
                const SectionTitle('Папки каталога'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: product.compatibleCategoryIds.map((catId) {
                    final cat = store.productCategoryById(catId);
                    return Chip(
                      label: Text(
                        cat != null
                            ? store
                                  .productCategoryPath(cat)
                                  .map((c) => c.name)
                                  .join(' › ')
                            : 'Папка',
                      ),
                      onDeleted: () {},
                    );
                  }).toList(),
                ),
                const SizedBox(height: 24),
              ],
              const SectionTitle('Производство'),
              const SizedBox(height: 10),
              Row(
                children: [
                  SizedBox(
                    width: 120,
                    child: NumberField(
                      controller: _quantity,
                      label: 'Кол-во, шт',
                      autofocus: false,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _produce(store, product),
                      icon: const Icon(Icons.precision_manufacturing),
                      label: const Text('Произвести / Списать'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    ),
    ),
  );
}

class _MoneyRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  final bool bold;

  const _MoneyRow({
    required this.label,
    required this.value,
    this.color,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        Text(
          value,
          style: TextStyle(
            color: color ?? Theme.of(context).colorScheme.onSurface,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
            fontSize: bold ? 18 : 15,
          ),
        ),
      ],
    ),
  );
}

/// Открывает папку каталога из карточки совместимости (только просмотр содержимого).
class _CompatibilityFolderScreen extends StatelessWidget {
  final String categoryId;
  const _CompatibilityFolderScreen({required this.categoryId});

  @override
  Widget build(BuildContext context) {
    return Consumer<AppStore>(
      builder: (context, store, _) {
        final cat = store.productCategoryById(categoryId);
        final products = store.productsInCategoryList(categoryId);
        return Scaffold(
          appBar: AppBar(title: Text(cat?.name ?? 'Папка')),
          body: products.isEmpty
              ? const EmptyState(
                  icon: Icons.folder_open_outlined,
                  title: 'В папке пока нет изделий',
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                  itemCount: products.length,
                  itemBuilder: (context, i) {
                    final p = products[i];
                    return Card(
                      margin: const EdgeInsets.symmetric(vertical: 6),
                      child: ListTile(
                        title: Text(p.name),
                        subtitle: Text(
                          [
                            if (p.article.isNotEmpty) 'Арт. ${p.article}',
                            'Остаток ${fmt(p.stock)} шт',
                          ].join(' • '),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  ProductDetailScreen(productId: p.id),
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}
