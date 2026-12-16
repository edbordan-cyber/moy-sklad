import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../models/material_category.dart';
import '../models/material_item.dart';
import '../models/product.dart';
import '../services/alert_controller.dart';
import '../services/photo_service.dart';
import '../theme.dart';
import '../utils.dart';
import 'card_move_menu.dart';
import 'material_category_editor.dart';
import 'material_editor_sheet.dart';
import 'photo_carousel.dart';
import 'product_detail_screen.dart';
import 'product_editor_screen.dart';
import 'widgets.dart';

class WarehouseScreen extends StatefulWidget {
  const WarehouseScreen({super.key});

  @override
  State<WarehouseScreen> createState() => _WarehouseScreenState();
}

class _WarehouseScreenState extends State<WarehouseScreen> {
  final _search = TextEditingController();
  final _finishedSearch = TextEditingController();
  String? _selectedCategoryId;
  int _tabIndex = 0; // 0 — Готовый запас, 1 — Склад материалов

  @override
  void dispose() {
    _search.dispose();
    _finishedSearch.dispose();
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
        SnackBar(
          content: Text(
            'Поступление: +${fmt(amount)} ${item.unit} — ${item.name}',
          ),
        ),
      );
    }
  }

  Future<void> _checkLow(AppStore store) async {
    final names = store.allLowStockNames;
    if (names.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Все позиции в норме — заканчивающихся материалов нет'),
        ),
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

  Future<void> _manageCategories(AppStore store) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => MaterialCategoryEditorSheet(store: store),
    );
  }

  Future<void> _showMaterialCardMenu(
    AppStore store,
    MaterialItem item,
    List<MaterialItem> visibleItems,
  ) async {
    HapticFeedback.mediumImpact();
    final index = visibleItems.indexWhere((e) => e.id == item.id);
    final searching = _search.text.trim().isNotEmpty;
    final action = await showCardMoveMenu(
      context,
      reorderEnabled: !searching,
      canMoveUp: index > 0,
      canMoveDown: index >= 0 && index < visibleItems.length - 1,
    );
    if (!mounted || action == null) return;
    switch (action) {
      case CardMoveMenuAction.up:
        await store.moveMaterialInVisibleList(
          item.id,
          -1,
          visibleItems.map((e) => e.id).toList(),
        );
      case CardMoveMenuAction.down:
        await store.moveMaterialInVisibleList(
          item.id,
          1,
          visibleItems.map((e) => e.id).toList(),
        );
      case CardMoveMenuAction.edit:
        await _openEditor(store, item);
      case CardMoveMenuAction.delete:
        await _delete(store, item);
    }
  }

  Future<void> _showFinishedCardMenu(
    AppStore store,
    Product product,
    List<Product> visibleItems,
  ) async {
    HapticFeedback.mediumImpact();
    final index = visibleItems.indexWhere((e) => e.id == product.id);
    final searching = _finishedSearch.text.trim().isNotEmpty;
    final action = await showCardMoveMenu(
      context,
      reorderEnabled: !searching,
      canMoveUp: index > 0,
      canMoveDown: index >= 0 && index < visibleItems.length - 1,
    );
    if (!mounted || action == null) return;
    switch (action) {
      case CardMoveMenuAction.up:
        await store.moveProductInVisibleList(
          product.id,
          -1,
          visibleItems.map((e) => e.id).toList(),
        );
      case CardMoveMenuAction.down:
        await store.moveProductInVisibleList(
          product.id,
          1,
          visibleItems.map((e) => e.id).toList(),
        );
      case CardMoveMenuAction.edit:
        final saved = await Navigator.push<bool>(
          context,
          MaterialPageRoute<bool>(
            builder: (_) => ProductEditorScreen(product: product),
          ),
        );
        if (saved == true && mounted) await store.reload();
      case CardMoveMenuAction.delete:
        await _deleteFinished(store, product);
    }
  }

  Future<void> _deleteFinished(AppStore store, Product product) async {
    final ok = await confirmAction(
      context,
      title: 'Удалить изделие?',
      message: '«${product.name}» будет удалено вместе с калькуляцией и фото.',
    );
    if (!ok || !mounted) return;
    await store.deleteProduct(product);
  }

  List<MaterialItem> _filteredItems(AppStore store) {
    final query = _search.text.trim().toLowerCase();
    return store.materials.where((m) {
      if (query.isNotEmpty && !m.name.toLowerCase().contains(query))
        return false;
      if (_selectedCategoryId == null) return true;
      return m.categoryId == _selectedCategoryId;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Склад'),
        actions: [
          IconButton(
            tooltip: 'Проверить остатки',
            icon: const Icon(Icons.notifications_active_outlined),
            onPressed: () => _checkLow(context.read<AppStore>()),
          ),
          IconButton(
            tooltip: 'Категории материалов',
            icon: const Icon(Icons.category_outlined),
            onPressed: () => _manageCategories(context.read<AppStore>()),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          final store = context.read<AppStore>();
          if (_tabIndex == 0) {
            Navigator.push<bool>(
              context,
              MaterialPageRoute<bool>(
                builder: (_) => const ProductEditorScreen(),
              ),
            ).then((saved) {
              if (saved == true && mounted) store.reload();
            });
          } else {
            _openEditor(store, null);
          }
        },
        icon: const Icon(Icons.add),
        label: Text(_tabIndex == 0 ? 'Добавить изделие' : 'Добавить материал'),
      ),
      body: Consumer<AppStore>(
        builder: (context, store, _) {
          if (store.loading)
            return const Center(child: CircularProgressIndicator());
          if (store.error != null) {
            return EmptyState(
              icon: Icons.error_outline,
              title: 'Ошибка загрузки данных',
              subtitle: store.error,
            );
          }
          final items = _filteredItems(store);
          final themeKind = AppThemeKind
              .values[store.settings.themeIndex % AppThemeKind.values.length];

          return Column(
            children: [
              _warehouseTabs(),
              if (_tabIndex == 0)
                Expanded(child: _finishedStockList(store))
              else ...[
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
                // Панель категорий (горизонтальные чипсы)
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      // Вкладка "Все"
                      _CategoryChip(
                        label: 'Все',
                        isSelected: _selectedCategoryId == null,
                        onTap: () => setState(() => _selectedCategoryId = null),
                      ),
                      ...store.materialCategories.map((cat) {
                        return _CategoryChip(
                          label: cat.name,
                          isSelected: _selectedCategoryId == cat.id,
                          onTap: () =>
                              setState(() => _selectedCategoryId = cat.id),
                        );
                      }).toList(),
                      const SizedBox(width: 8),
                    ],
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
                        border: Border.all(
                          color: Colors.redAccent.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            color: Colors.redAccent,
                          ),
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
                          title: _selectedCategoryId == null
                              ? (queryIsEmpty(store)
                                    ? 'Склад пока пуст'
                                    : 'Ничего не найдено')
                              : 'В категории нет материалов',
                          subtitle: _selectedCategoryId == null
                              ? (queryIsEmpty(store)
                                    ? 'Добавьте первый материал — трубы, отводы, фланцы, гайки и другое.'
                                    : 'Попробуйте изменить запрос.')
                              : 'Добавьте материалы в эту категорию.',
                          actionLabel:
                              _selectedCategoryId == null && queryIsEmpty(store)
                              ? 'Добавить материал'
                              : null,
                          onAction:
                              _selectedCategoryId == null && queryIsEmpty(store)
                              ? () => _openEditor(store, null)
                              : null,
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                          itemCount: items.length,
                          itemBuilder: (context, index) => _MaterialCard(
                            item: items[index],
                            categoryName: items[index].categoryId == null
                                ? null
                                : store
                                      .materialCategoryById(
                                        items[index].categoryId!,
                                      )
                                      ?.name,
                            onPlus: () => _adjust(store, items[index], 1),
                            onMinus: () => _adjust(store, items[index], -1),
                            onEdit: () => _openEditor(store, items[index]),
                            onDelete: () => _delete(store, items[index]),
                            onLongPress: () => _showMaterialCardMenu(
                              store,
                              items[index],
                              items,
                            ),
                          ),
                        ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  /// Переключатель вкладок склада: Готовый запас / Склад материалов.
  Widget _warehouseTabs() {
    Widget tab(String label, int index) {
      final selected = _tabIndex == index;
      final scheme = Theme.of(context).colorScheme;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _tabIndex = index),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: selected ? scheme.primary : scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: selected
                    ? scheme.onPrimary
                    : scheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: Row(
        children: [tab('Готовый запас', 0), tab('Склад материалов', 1)],
      ),
    );
  }

  Future<void> _adjustFinished(
    AppStore store,
    Product product,
    double delta,
  ) async {
    final amount = await showDialog<double?>(
      context: context,
      builder: (dialogContext) => _AdjustProductDialog(
        delta: delta,
        productName: product.name,
        currentStock: product.stock,
      ),
    );
    if (amount == null || amount == 0 || !mounted) return;
    final low = await store.adjustProductStock(
      product.id,
      delta > 0 ? amount : -amount,
    );
    if (!mounted) return;
    if (delta < 0) {
      await AlertController.instance.showLowStock(low, store.settings);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Поступление: +${fmt(amount)} шт — ${product.name}'),
        ),
      );
    }
  }

  Widget _finishedStockList(AppStore store) {
    final query = _finishedSearch.text.trim().toLowerCase().replaceAll('#', '');
    final items = store.products.where((p) {
      if (query.isEmpty) return true;
      final compatCatNames = p.compatibleCategoryIds
          .map((id) => store.productCategoryById(id)?.name ?? '')
          .join(' ')
          .toLowerCase();
      return p.name.toLowerCase().contains(query) ||
          p.article.toLowerCase().contains(query) ||
          p.compatibilityTags.toLowerCase().contains(query) ||
          compatCatNames.contains(query);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: TextField(
            controller: _finishedSearch,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Поиск по названию или артикулу...',
              prefixIcon: Icon(Icons.search),
            ),
          ),
        ),
        if (store.lowFinishedProducts.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF421A1E),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Colors.redAccent.withValues(alpha: 0.5),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: Colors.redAccent,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Готовых изделий ниже порога: ${store.lowFinishedProducts.length}',
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ),
        Expanded(
          child: items.isEmpty
              ? const EmptyState(
                  icon: Icons.inventory_2_outlined,
                  title: 'Готовых изделий пока нет',
                  subtitle: 'Произведите изделие в каталоге — оно появится здесь с остатком.',
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                  itemCount: items.length,
                  itemBuilder: (context, index) => _FinishedCard(
                    product: items[index],
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            ProductDetailScreen(productId: items[index].id),
                      ),
                    ),
                    onPlus: () => _adjustFinished(store, items[index], 1),
                    onMinus: () => _adjustFinished(store, items[index], -1),
                    onLongPress: () =>
                        _showFinishedCardMenu(store, items[index], items),
                  ),
                ),
        ),
      ],
    );
  }

  bool queryIsEmpty(AppStore store) {
    return _search.text.trim().isEmpty;
  }
}

class _FinishedCard extends StatelessWidget {
  final Product product;
  final VoidCallback onTap;
  final VoidCallback onPlus;
  final VoidCallback onMinus;
  final VoidCallback onLongPress;

  const _FinishedCard({
    required this.product,
    required this.onTap,
    required this.onPlus,
    required this.onMinus,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final low = product.isLowFinished;
    return Card(
      color: low ? const Color(0xFF3A171B) : null,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: low ? Colors.redAccent : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (product.photos.isNotEmpty)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(11),
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: StoredImage(
                          fileName: product.photos.first,
                          fit: BoxFit.cover,
                        ),
                      ),
                    )
                  else
                    Icon(
                      low
                          ? Icons.warning_amber_rounded
                          : Icons.precision_manufacturing_outlined,
                      color: low
                          ? Colors.redAccent
                          : Theme.of(context).colorScheme.primary,
                    ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          product.name,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (product.article.isNotEmpty)
                          Text(
                            'Арт. ${product.article}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white60,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: Colors.white38),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 16,
                runSpacing: 6,
                children: [
                  _ChipInfo(
                    label: 'Остаток',
                    value: '${fmt(product.stock)} шт',
                  ),
                  _ChipInfo(
                    label: 'Мин. порог',
                    value: '${fmt(product.minStock)} шт',
                  ),
                  _ChipInfo(
                    label: 'Обычная цена',
                    value: money(product.effectiveRegularPrice),
                  ),
                  if (product.wholesalePrice != null)
                    _ChipInfo(
                      label: 'Оптовая',
                      value: money(product.wholesalePrice!),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onMinus,
                      icon: const Icon(Icons.remove_rounded, size: 18),
                      label: const Text('Списать'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.redAccent,
                        iconColor: Colors.redAccent,
                        side: const BorderSide(
                          color: Colors.redAccent,
                          width: 1,
                        ),
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        alignment: Alignment.center,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onPlus,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Пополнить'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.greenAccent,
                        iconColor: Colors.greenAccent,
                        side: const BorderSide(
                          color: Colors.greenAccent,
                          width: 1,
                        ),
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        alignment: Alignment.center,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AdjustProductDialog extends StatefulWidget {
  final double delta;
  final String productName;
  final double currentStock;

  const _AdjustProductDialog({
    required this.delta,
    required this.productName,
    required this.currentStock,
  });

  @override
  State<_AdjustProductDialog> createState() => _AdjustProductDialogState();
}

class _AdjustProductDialogState extends State<_AdjustProductDialog> {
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
    title: Text(widget.delta > 0 ? 'Пополнение запаса' : 'Списание запаса'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${widget.productName} — текущий остаток ${fmt(widget.currentStock)} шт',
        ),
        const SizedBox(height: 12),
        NumberField(
          controller: _amount,
          label: 'Количество',
          suffix: 'шт',
          autofocus: true,
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Отмена'),
      ),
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

class _CategoryChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _CategoryChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: isSelected
                ? Theme.of(context).colorScheme.onPrimary
                : Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}

/// Миниатюра фото материала. При отсутствии фото — нейтральная иконка.
/// Нажатие открывает фото на весь экран.
class _MaterialPhotoThumb extends StatelessWidget {
  final List<String> photos;
  final bool low;

  const _MaterialPhotoThumb({required this.photos, required this.low});

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final hasPhoto = photos.isNotEmpty;
    final thumb = Container(
      width: 52,
      height: 52,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFF1A2429),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: low ? Colors.redAccent : accent.withValues(alpha: 0.35),
        ),
      ),
      child: hasPhoto
          ? Stack(
              fit: StackFit.expand,
              children: [
                StoredImage(
                  fileName: photos.first,
                  folder: PhotoService.materialPhotosDirName,
                ),
                const Positioned(
                  right: 3,
                  bottom: 2,
                  child: Icon(
                    Icons.photo_camera_rounded,
                    size: 12,
                    color: Colors.white70,
                  ),
                ),
                if (photos.length > 1)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: const BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.only(
                          bottomLeft: Radius.circular(8),
                        ),
                      ),
                      child: Text(
                        '${photos.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            )
          : Icon(
              low ? Icons.warning_amber_rounded : Icons.inventory_2_outlined,
              color: low ? Colors.redAccent : accent,
              size: 26,
            ),
    );
    if (!hasPhoto) return thumb;
    return Tooltip(
      message: 'Открыть фото',
      child: GestureDetector(
        onTap: () => openPhotoViewer(
          context,
          photos,
          0,
          folder: PhotoService.materialPhotosDirName,
        ),
        child: thumb,
      ),
    );
  }
}

class _MaterialCard extends StatelessWidget {
  final MaterialItem item;
  final String? categoryName;
  final VoidCallback onPlus;
  final VoidCallback onMinus;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onLongPress;

  const _MaterialCard({
    required this.item,
    this.categoryName,
    required this.onPlus,
    required this.onMinus,
    required this.onEdit,
    required this.onDelete,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final low = item.isLow;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onLongPress: onLongPress,
      child: Card(
        color: low
            ? const Color(0xFF3A171B)
            : AppThemeCard.color(
                AppThemeKind.values[Theme.of(context).brightness ==
                        Brightness.light
                    ? 2
                    : 0],
              ),
        margin: const EdgeInsets.symmetric(vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: low ? Colors.redAccent : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _MaterialPhotoThumb(photos: item.photos, low: low),
                  const SizedBox(width: 10),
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
                        if (categoryName != null)
                          Text(
                            'Категория: $categoryName',
                            style: const TextStyle(
                              color: Colors.white60,
                              fontSize: 11,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    tooltip: 'Изменить',
                    onPressed: onEdit,
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Удалить',
                    onPressed: onDelete,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 16,
                runSpacing: 6,
                children: [
                  _ChipInfo(
                    label: 'Остаток',
                    value: '${fmt(item.stock)} ${item.unit}',
                  ),
                  _ChipInfo(label: 'Цена', value: money(item.price)),
                  _ChipInfo(
                    label: 'Порог',
                    value: '${fmt(item.minThreshold)} ${item.unit}',
                  ),
                  _ChipInfo(label: 'Стоимость', value: money(item.stockValue)),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onMinus,
                      icon: const Icon(Icons.remove_rounded, size: 18),
                      label: const Text('Списать'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.redAccent,
                        iconColor: Colors.redAccent,
                        side: const BorderSide(
                          color: Colors.redAccent,
                          width: 1,
                        ),
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        alignment: Alignment.center,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onPlus,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Пополнить'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.greenAccent,
                        iconColor: Colors.greenAccent,
                        side: const BorderSide(
                          color: Colors.greenAccent,
                          width: 1,
                        ),
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        alignment: Alignment.center,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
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
        TextSpan(
          text: value,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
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
        Text(
          '${widget.item.name} — текущий остаток ${fmt(widget.item.stock)} ${widget.item.unit}',
        ),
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
          children: [1, 5, 10]
              .map(
                (value) => ActionChip(
                  label: Text('${widget.delta > 0 ? '+' : '−'}$value'),
                  onPressed: () => _amount.text = value.toString(),
                ),
              )
              .toList(),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Отмена'),
      ),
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
