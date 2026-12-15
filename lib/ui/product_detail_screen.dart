import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../models/product.dart';
import '../services/alert_controller.dart';
import '../utils.dart';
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

  void _openLinkedProduct(String id) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProductDetailScreen(productId: id),
      ),
    );
  }

  Widget _linkedRow(
    AppStore store,
    String title,
    IconData icon,
    List<String> ids,
  ) {
    if (ids.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        color: const Color(0xFF172126),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: Colors.white60,
                ),
              ),
            ),
            ...ids.map((id) {
              final linked = store.productById(id);
              return ListTile(
                leading: Icon(icon, color: Colors.tealAccent),
                title: Text(linked?.name ?? 'Изделие'),
                subtitle: linked == null || linked.article.isEmpty
                    ? null
                    : Text('Арт. ${linked.article}'),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () => _openLinkedProduct(id),
              );
            }),
          ],
        ),
      ),
    );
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
    appBar: AppBar(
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
                        color: Theme.of(context)
                            .colorScheme
                            .primary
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
                  style: const TextStyle(color: Colors.white70),
                ),
              ],
              const SizedBox(height: 20),
              const SectionTitle('Калькуляция'),
              const SizedBox(height: 10),
              if (product.components.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'Компоненты не добавлены',
                    style: TextStyle(color: Colors.white60),
                  ),
                )
              else
                Card(
                  color: const Color(0xFF172126),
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
                            color: short ? Colors.redAccent : null,
                          ),
                        ),
                        title: Text(material?.name ?? component.materialName),
                        subtitle: Text(
                          '${fmt(component.quantity)} ${component.unit} × ${money(price)}'
                          '${short ? '  •  на складе ${fmt(material!.stock)} ${material.unit}' : ''}',
                          style: TextStyle(
                            color: short ? Colors.redAccent : Colors.white60,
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
                    color: const Color(0xFF421A1E),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Нехватка на складе:\n'
                    '${shortages.map((s) => '• ${s.materialName}: нужно ${fmt(s.needed)} ${s.unit}, есть ${fmt(s.available)} ${s.unit}').join('\n')}',
                    style: const TextStyle(color: Colors.redAccent),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              const SectionTitle('Финансы'),
              const SizedBox(height: 10),
              Card(
                color: const Color(0xFF172126),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      _MoneyRow(
                        label: 'Себестоимость',
                        value: money(product.cost),
                      ),
                      if (product.regularPrice != null ||
                          product.salePrice > 0)
                        _MoneyRow(
                          label: 'Обычная',
                          value: money(product.effectiveRegularPrice),
                        ),
                      if (product.wholesalePrice != null)
                        _MoneyRow(
                          label: 'Оптовая',
                          value: money(product.wholesalePrice!),
                        ),
                      const Divider(),
                      _MoneyRow(
                        label: 'Чистая прибыль',
                        value: money(product.profit),
                        color: product.profit >= 0
                            ? Colors.greenAccent
                            : Colors.redAccent,
                        bold: true,
                      ),
                    ],
                  ),
                ),
              ),
              if (product.tagList.isNotEmpty ||
                  product.engineIds.isNotEmpty ||
                  product.compatibleProductIds.isNotEmpty) ...[
                const SizedBox(height: 24),
                const SectionTitle('Совместимость'),
                const SizedBox(height: 10),
                if (product.tagList.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: product.tagList
                          .map(
                            (tag) => Chip(
                              label: Text(tag),
                              labelPadding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                _linkedRow(
                  store,
                  'ДВИГАТЕЛИ',
                  Icons.engineering_outlined,
                  product.engineIds,
                ),
                _linkedRow(
                  store,
                  'СОВМЕСТИМЫЕ ДЕТАЛИ',
                  Icons.build_outlined,
                  product.compatibleProductIds,
                ),
              ],
              const SizedBox(height: 24),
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
        Text(label, style: const TextStyle(color: Colors.white70)),
        Text(
          value,
          style: TextStyle(
            color: color ?? Colors.white,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
            fontSize: bold ? 18 : 15,
          ),
        ),
      ],
    ),
  );
}
