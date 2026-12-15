import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../models/product.dart';
import '../utils.dart';
import 'product_detail_screen.dart';
import 'product_editor_screen.dart';
import 'product_helpers.dart';
import 'widgets.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _openEditor(AppStore store, Product? product) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => ProductEditorScreen(product: product),
      ),
    );
    if (saved == true && mounted) {
      await store.reload();
    }
  }

  void _openDetail(Product product) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProductDetailScreen(productId: product.id)),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Каталог изделий')),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _openEditor(context.read<AppStore>(), null),
          icon: const Icon(Icons.add),
          label: const Text('Добавить изделие'),
        ),
        body: Consumer<AppStore>(
          builder: (context, store, _) {
            if (store.loading) return const Center(child: CircularProgressIndicator());
            if (store.error != null) {
              return EmptyState(icon: Icons.error_outline, title: 'Ошибка загрузки', subtitle: store.error);
            }
            final query = _search.text.trim().toLowerCase();
            final items = store.products
                .where((p) => query.isEmpty || p.name.toLowerCase().contains(query))
                .toList();

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      hintText: 'Поиск по изделиям',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                ),
                Expanded(
                  child: items.isEmpty
                      ? EmptyState(
                          icon: Icons.precision_manufacturing_outlined,
                          title: query.isEmpty ? 'Каталог пока пуст' : 'Ничего не найдено',
                          subtitle: query.isEmpty
                              ? 'Создайте модель, добавьте фото и калькуляцию материалов.'
                              : 'Попробуйте изменить запрос.',
                          actionLabel: query.isEmpty ? 'Добавить изделие' : null,
                          onAction: query.isEmpty ? () => _openEditor(store, null) : null,
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                          itemCount: items.length,
                          itemBuilder: (context, index) {
                            final product = items[index];
                            final shortages = findShortages(product, store);
                            return _ProductCard(
                              product: product,
                              shortages: shortages.length,
                              onTap: () => _openDetail(product),
                              onEdit: () => _openEditor(store, product),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
      );
}

class _ProductCard extends StatelessWidget {
  final Product product;
  final int shortages;
  final VoidCallback onTap;
  final VoidCallback onEdit;

  const _ProductCard({
    required this.product,
    required this.shortages,
    required this.onTap,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final profitColor = product.profit >= 0 ? Colors.greenAccent : Colors.redAccent;
    return Card(
      color: const Color(0xFF172126),
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 88,
                  height: 88,
                  child: product.photos.isEmpty
                      ? Container(
                          color: const Color(0xFF253137),
                          child: const Icon(Icons.directions_car_outlined, color: Colors.white38, size: 36),
                        )
                      : StoredImage(fileName: product.photos.first),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            product.name,
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 20),
                          tooltip: 'Изменить',
                          onPressed: onEdit,
                        ),
                      ],
                    ),
                    if (product.description.isNotEmpty)
                      Text(
                        product.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white60, fontSize: 13),
                      ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 12,
                      children: [
                        Text('Себест.: ${money(product.cost)}', style: const TextStyle(fontSize: 13)),
                        Text('Продажа: ${money(product.salePrice)}', style: const TextStyle(fontSize: 13)),
                        Text(
                          'Прибыль: ${money(product.profit)}',
                          style: TextStyle(fontSize: 13, color: profitColor, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.layers_outlined, size: 15, color: Colors.white54),
                        const SizedBox(width: 4),
                        Text('${product.components.length} компонента', style: const TextStyle(fontSize: 12, color: Colors.white60)),
                        if (shortages > 0) ...[
                          const SizedBox(width: 12),
                          const Icon(Icons.warning_amber_rounded, size: 15, color: Colors.redAccent),
                          const SizedBox(width: 4),
                          Text('Нехватка: $shortages', style: const TextStyle(fontSize: 12, color: Colors.redAccent)),
                        ],
                      ],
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
}
