import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../models/product.dart';
import '../models/product_category.dart';
import '../theme.dart';
import '../utils.dart';
import 'product_category_editor.dart';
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
  String? _currentCategoryId; // null = все
  List<String> _breadcrumbIds = []; // путь от корня к текущей категории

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
      MaterialPageRoute(
        builder: (_) => ProductDetailScreen(productId: product.id),
      ),
    );
  }

  Future<void> _manageCategories(AppStore store) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ProductCategoryEditorSheet(store: store),
    );
  }

  List<Product> _filteredItems(AppStore store) {
    final query = _search.text.trim().toLowerCase();
    return store.products.where((p) {
      if (query.isNotEmpty && !p.name.toLowerCase().contains(query))
        return false;
      if (_currentCategoryId == null) return true;
      return p.categoryId == _currentCategoryId;
    }).toList();
  }

  ProductCategory? _currentCategory(AppStore store) {
    if (_currentCategoryId == null) return null;
    return store.productCategoryById(_currentCategoryId!);
  }

  List<ProductCategory> _breadcrumb(AppStore store) {
    final result = <ProductCategory>[];
    var id = _currentCategoryId;
    while (id != null) {
      final cat = store.productCategoryById(id);
      if (cat == null) break;
      result.insert(0, cat);
      id = cat.parentId;
    }
    return result;
  }

  void _selectCategory(String? catId) {
    setState(() {
      _currentCategoryId = catId;
      _breadcrumbIds = _breadcrumb(context.read<AppStore>());
    });
  }

  void _goUp(AppStore store) {
    final cat = _currentCategory(store);
    if (cat == null || cat.parentId == null) {
      setState(() {
        _currentCategoryId = null;
        _breadcrumbIds = [];
      });
      return;
    }
    setState(() {
      _currentCategoryId = cat.parentId;
      _breadcrumbIds = _breadcrumb(store);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Каталог изделий'),
        actions: [
          IconButton(
            tooltip: 'Категории каталога',
            icon: const Icon(Icons.category_outlined),
            onPressed: () => _manageCategories(context.read<AppStore>()),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(context.read<AppStore>(), null),
        icon: const Icon(Icons.add),
        label: const Text('Добавить изделие'),
      ),
      body: Consumer<AppStore>(
        builder: (context, store, _) {
          if (store.loading)
            return const Center(child: CircularProgressIndicator());
          if (store.error != null) {
            return EmptyState(
              icon: Icons.error_outline,
              title: 'Ошибка загрузки',
              subtitle: store.error,
            );
          }
          final items = _filteredItems(store);
          final currentCat = _currentCategory(store);
          final breadcrumb = _breadcrumb(store);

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
              // Хлебные крошки навигации
              if (breadcrumb.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.arrow_back, size: 20),
                            onPressed: () => _goUp(store),
                            tooltip: 'На уровень выше',
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              breadcrumb.map((c) => c.name).join(' › '),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              if (currentCat != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  color: Colors.redAccent.withValues(alpha: 0.2),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        size: 16,
                        color: Colors.orange,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Раздел: ${currentCat.name}',
                          style: const TextStyle(
                            fontSize: 13,
                            color: Colors.orangeAccent,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => _selectCategory(null),
                        child: const Text('Все изделия'),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: items.isEmpty
                    ? EmptyState(
                        icon: Icons.precision_manufacturing_outlined,
                        title: currentCat != null
                            ? 'В разделе нет изделий'
                            : (queryIsEmpty(store)
                                  ? 'Каталог пока пуст'
                                  : 'Ничего не найдено'),
                        subtitle: currentCat != null
                            ? 'Добавьте первое изделие в этот раздел.'
                            : (queryIsEmpty(store)
                                  ? 'Создайте модель, добавьте фото и калькуляцию материалов.'
                                  : 'Попробуйте изменить запрос.'),
                        actionLabel: queryIsEmpty(store)
                            ? 'Добавить изделие'
                            : null,
                        onAction: queryIsEmpty(store)
                            ? () => _openEditor(store, null)
                            : null,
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

  bool queryIsEmpty(AppStore store) {
    return _search.text.trim().isEmpty;
  }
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
    final profitColor = product.profit >= 0
        ? Colors.greenAccent
        : Colors.redAccent;
    return Card(
      color: AppThemeCard.color(
        AppThemeKind.values[Theme.of(context).brightness == Brightness.light
            ? 2
            : 0],
      ),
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
                          child: const Icon(
                            Icons.directions_car_outlined,
                            color: Colors.white38,
                            size: 36,
                          ),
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
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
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
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 13,
                        ),
                      ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 12,
                      children: [
                        Text(
                          'Себест.: ${money(product.cost)}',
                          style: const TextStyle(fontSize: 13),
                        ),
                        Text(
                          'Продажа: ${money(product.salePrice)}',
                          style: const TextStyle(fontSize: 13),
                        ),
                        Text(
                          'Прибыль: ${money(product.profit)}',
                          style: TextStyle(
                            fontSize: 13,
                            color: profitColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          Icons.layers_outlined,
                          size: 15,
                          color: Colors.white54,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${product.components.length} компонента',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.white60,
                          ),
                        ),
                        if (product.categoryId != null) ...[
                          const SizedBox(width: 12),
                          const Icon(
                            Icons.label_outlined,
                            size: 15,
                            color: Colors.white54,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Раздел',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white54,
                            ),
                          ),
                        ],
                        if (shortages > 0) ...[
                          const SizedBox(width: 12),
                          const Icon(
                            Icons.warning_amber_rounded,
                            size: 15,
                            color: Colors.redAccent,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Нехватка: $shortages',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.redAccent,
                            ),
                          ),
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
