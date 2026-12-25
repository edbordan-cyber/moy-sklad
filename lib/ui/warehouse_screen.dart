import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../models/material_category.dart';
import '../models/product_category.dart';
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

/// Тематические цвета склада: не зависят от захардкоженных светлых/тёмных палитр.
Color _whSecondaryText(BuildContext context) =>
    Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.62);
Color _whMutedIcon(BuildContext context) =>
    Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.42);
Color _whError(BuildContext context) => Theme.of(context).colorScheme.error;
Color _whPlus(BuildContext context) =>
    Theme.of(context).brightness == Brightness.light
        ? const Color(0xFF15803D)
        : Colors.greenAccent;
Color _whLowCard(BuildContext context) =>
    Theme.of(context).colorScheme.errorContainer;

/// Улучшенный экран склада материалов с фильтрами, сортировкой, компактным режимом и группировкой.
class WarehouseScreen extends StatefulWidget {
  const WarehouseScreen({super.key});

  @override
  State<WarehouseScreen> createState() => _WarehouseScreenState();
}

class _WarehouseScreenState extends State<WarehouseScreen> {
  final _search = TextEditingController();
  final _finishedSearch = TextEditingController();
  String? _selectedCategoryId;
  int _tabIndex = 0; // 0 — Изделия, 1 — Склад материалов
  
  // Состояния для вкладки "Склад материалов"
  MaterialFilter _currentFilter = MaterialFilter.all;
  MaterialSort _currentSort = MaterialSort.inStockFirst;
  bool _compactMode = false;
  bool _groupByCategory = true;
  
  // Состояния для вкладки "Изделия"
  ProductFilter _finishedFilter = ProductFilter.all;
  ProductSort _finishedSort = ProductSort.inStockFirst;
  bool _finishedCompactMode = false;
  bool _finishedGroupByCategory = true;

  // Каскадный фильтр Изделия: Марка -> Модель -> Двигатель
  String? _brandFilterId;
  String? _modelFilterId;
  String? _engineFilterId;

  /// Сворачивание шапки и FAB управляется отдельным ValueNotifier:
  /// прокрутка не вызывает setState всего экрана и не перестраивает список.
  final ValueNotifier<bool> _headerVisible = ValueNotifier<bool>(true);

  // Кэш отфильтрованных списков, чтобы не пересчитывать на каждый build/скролл.
  List<MaterialItem>? _cachedMaterials;
  List<Product>? _cachedFinished;
  List<MaterialItem>? _cachedMaterialsSource;
  List<Product>? _cachedFinishedSource;
  String _materialsCacheKey = '';
  String _finishedCacheKey = '';

  @override
  void dispose() {
    _search.dispose();
    _finishedSearch.dispose();
    _headerVisible.dispose();
    super.dispose();
  }

  Future<void> _openEditor(AppStore store, MaterialItem? item) async {
    final saved = await showMaterialEditor(context, item);
    if (saved == null || !mounted) return;
    try {
      await store.saveMaterial(saved);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Ошибка сохранения материала: $e'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
      return;
    }
    // Сбрасываем кэш после сохранения, чтобы гарантировать обновление списка
    _cachedMaterials = null;
    _cachedMaterialsSource = null;
    _materialsCacheKey = '';
    if (mounted) setState(() {});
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

  /// Кэшированный результат фильтрации/сортировки материалов.
  /// Пересчитывается только при смене данных в AppStore или фильтров.
  List<MaterialItem> _getFilteredAndSortedItems(AppStore store) {
    final key = '${_search.text}|$_selectedCategoryId|'
        '${_currentFilter.index}|${_currentSort.index}';
    if (_cachedMaterials != null &&
        _cachedMaterialsSource != null &&
        identical(_cachedMaterialsSource, store.materials) &&
        key == _materialsCacheKey) {
      return _cachedMaterials!;
    }
    var items = store.materials.where((m) {
      final query = _search.text.trim().toLowerCase();
      if (query.isNotEmpty && !m.name.toLowerCase().contains(query))
        return false;
      if (_selectedCategoryId == null) return true;
      return m.categoryId == _selectedCategoryId;
    }).toList();

    // Фильтры
    switch (_currentFilter) {
      case MaterialFilter.inStock:
        items = items.where((m) => m.stock > 0).toList();
        break;
      case MaterialFilter.belowThreshold:
        items = items.where((m) => m.isLow).toList();
        break;
      case MaterialFilter.all:
      default:
        break;
    }

    // Сортировка
    switch (_currentSort) {
      case MaterialSort.inStockFirst:
        items.sort((a, b) {
          final aInStock = a.stock > 0 ? 0 : 1;
          final bInStock = b.stock > 0 ? 0 : 1;
          if (aInStock != bInStock) return aInStock.compareTo(bInStock);
          return a.sortOrder.compareTo(b.sortOrder);
        });
        break;
      case MaterialSort.byArticle:
        items.sort((a, b) => a.name.compareTo(b.name)); // Используем name как артикул
        break;
      case MaterialSort.byName:
        items.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        break;
    }

    _cachedMaterials = items;
    _cachedMaterialsSource = store.materials;
    _materialsCacheKey = key;
    return items;
  }

  /// Проверяет, есть ли критические позиции (stock < minThreshold И minThreshold > 0)
  bool _hasCriticalItems(AppStore store) {
    return store.materials.any((m) => m.minThreshold > 0 && m.stock < m.minThreshold);
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;

    // В самом верху всегда показываем панели.
    if (notification.metrics.pixels <= 0) {
      if (!_headerVisible.value) _headerVisible.value = true;
      return false;
    }

    if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0;
      // Порог, чтобы исключить дрожание на границе скролла.
      if (delta > 4 &&
          _headerVisible.value &&
          notification.metrics.maxScrollExtent > _headerExtent() + 48) {
        _headerVisible.value = false;
      } else if (delta < -4 && !_headerVisible.value) {
        _headerVisible.value = true;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      floatingActionButton: ValueListenableBuilder<bool>(
        valueListenable: _headerVisible,
        builder: (context, fabVisible, _) => AnimatedSlide(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          offset: fabVisible ? Offset.zero : const Offset(0, 2.2),
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 180),
            opacity: fabVisible ? 1 : 0,
            child: FloatingActionButton.extended(
              onPressed: () async {
                final store = context.read<AppStore>();
                if (_tabIndex == 0) {
                  await _pickFinishedFromCatalog(store);
                } else {
                  await _openEditor(store, null);
                }
              },
              icon: const Icon(Icons.add),
              label: Text(_tabIndex == 0 ? 'Добавить изделие' : 'Добавить материал'),
            ),
          ),
        ),
      ),
      body: Consumer<AppStore>(
        builder: (context, store, _) {
          if (store.loading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (store.error != null) {
            return EmptyState(
              icon: Icons.error_outline,
              title: 'Ошибка загрузки данных',
              subtitle: store.error,
            );
          }
          final items = _getFilteredAndSortedItems(store);
          final criticalMaterials = store.materials
              .where((m) => m.minThreshold > 0 && m.stock < m.minThreshold)
              .toList();

          final headerHeight = _headerExtent();
          return SafeArea(
            top: true,
            bottom: false,
            child: Column(
              children: [
                // Шапка стоит над списком, а не внутри него: карточки не
                // заезжают под фильтры и не прыгают при её сворачивании.
                ValueListenableBuilder<bool>(
                  valueListenable: _headerVisible,
                  builder: (context, headerVisible, _) => ClipRect(
                    child: AnimatedSize(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeInOutCubic,
                      alignment: Alignment.topCenter,
                      child: headerVisible
                          ? SizedBox(
                              height: headerHeight,
                              child: Material(
                                color: Theme.of(context).scaffoldBackgroundColor,
                                child: _buildCollapsibleHeader(store),
                              ),
                            )
                          : const SizedBox(width: double.infinity, height: 0),
                    ),
                  ),
                ),
                Expanded(
                  child: NotificationListener<ScrollNotification>(
              onNotification: _onScrollNotification,
              child: CustomScrollView(
                slivers: [
                  if (_tabIndex == 0)
                    ..._buildFinishedSlivers(store)
                  else ...[
                    if (criticalMaterials.isNotEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: scheme.errorContainer,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: scheme.error.withValues(alpha: 0.5),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.warning_amber_rounded, color: scheme.error),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Критических позиций: ${criticalMaterials.length}',
                                    style: TextStyle(color: scheme.onErrorContainer),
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
                      ),
                    if (items.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: EmptyState(
                          icon: Icons.inventory_2_outlined,
                          title: _selectedCategoryId == null
                              ? (_search.text.trim().isEmpty ? 'Склад пуст' : 'Ничего не найдено')
                              : 'В категории нет материалов',
                          subtitle: _selectedCategoryId == null
                              ? (_search.text.trim().isEmpty
                                    ? 'Добавьте первый материал — трубы, отводы, фланцы, гайки и другое.'
                                    : 'Попробуйте изменить запрос.')
                              : 'Добавьте материалы в эту категорию.',
                          actionLabel: _selectedCategoryId == null && _search.text.trim().isEmpty ? 'Добавить материал' : null,
                          onAction: _selectedCategoryId == null && _search.text.trim().isEmpty ? () => _openEditor(store, null) : null,
                        ),
                      )
                    else
                      ..._buildMaterialSlivers(store, items),
                    const SliverToBoxAdapter(child: SizedBox(height: 96)),
                  ],
                ],
              ),
            ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Высота сворачиваемой верхней панели (должна совпадать с суммой строк
  /// в _buildCollapsibleHeader).
  double _headerExtent() =>
      56 + 54 + 56 + 48 + (_tabIndex == 0 ? 56 : (_groupByCategory ? 44 : 0));

  /// Вся верхняя панель «Склад»: заголовок, переключатель вкладок,
  /// поиск, фильтры и каскад/категории — скрывается и возвращается целиком.
  /// Высота фиксирована и совпадает с [_headerExtent], чтобы список карточек
  /// всегда начинался строго ниже панели (без наложения/перекрытия).
  Widget _buildCollapsibleHeader(AppStore store) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 56,
          child: Row(
            children: [
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  'Склад',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Проверить остатки',
                icon: const Icon(Icons.notifications_active_outlined),
                onPressed: () => _checkLow(store),
              ),
              IconButton(
                tooltip: 'Категории материалов',
                icon: const Icon(Icons.category_outlined),
                onPressed: () => _manageCategories(store),
              ),
            ],
          ),
        ),
        SizedBox(height: 54, child: _warehouseTabs()),
        SizedBox(
          height: 56,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: TextField(
              controller: _tabIndex == 0 ? _finishedSearch : _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: _tabIndex == 0
                    ? 'Поиск по названию или артикулу...'
                    : 'Поиск по материалам',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              ),
            ),
          ),
        ),
        if (_tabIndex == 0) ...[
          SizedBox(height: 48, child: _buildFinishedToolbar(store)),
          SizedBox(height: 56, child: _buildFinishedCascadeFilters(store)),
        ] else ...[
          SizedBox(height: 48, child: _buildToolbar(store)),
          if (_groupByCategory)
            SizedBox(height: 44, child: _buildCategoryChips(store)),
        ],
      ],
    );
  }

  /// Горизонтальные чипсы категорий материалов (фиксированная высота).
  Widget _buildCategoryChips(AppStore store) {
    return ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      children: [
        _CategoryChip(
          label: 'Все',
          isSelected: _selectedCategoryId == null,
          onTap: () => setState(() => _selectedCategoryId = null),
        ),
        ...store.materialCategories.map((cat) {
          return _CategoryChip(
            label: cat.name,
            isSelected: _selectedCategoryId == cat.id,
            onTap: () => setState(() => _selectedCategoryId = cat.id),
          );
        }),
        const SizedBox(width: 8),
      ],
    );
  }

  /// Панель инструментов: фильтры, сортировка, вид, группировка
  Widget _buildToolbar(AppStore store) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
        // Фильтры
        ChoiceChip(
          label: const Text('Все'),
          selected: _currentFilter == MaterialFilter.all,
          onSelected: (_) => setState(() => _currentFilter = MaterialFilter.all),
          tooltip: 'Показать все материалы',
        ),
        ChoiceChip(
          label: const Text('В наличии'),
          selected: _currentFilter == MaterialFilter.inStock,
          onSelected: (_) => setState(() => _currentFilter = MaterialFilter.inStock),
          tooltip: 'Только с остатком > 0',
        ),
        ChoiceChip(
          label: const Text('Ниже порога'),
          selected: _currentFilter == MaterialFilter.belowThreshold,
          onSelected: (_) => setState(() => _currentFilter = MaterialFilter.belowThreshold),
          tooltip: 'Только ниже мин. порога (minThreshold > 0)',
        ),
        const SizedBox(width: 12),
        // Сортировка
        PopupMenuButton<MaterialSort>(
          tooltip: 'Сортировка',
          icon: const Icon(Icons.sort),
          onSelected: (value) => setState(() => _currentSort = value),
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: MaterialSort.inStockFirst,
              child: Row(
                children: [
                  Icon(Icons.inventory_2_outlined, size: 20),
                  SizedBox(width: 8),
                  Text('Сначала в наличии'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: MaterialSort.byName,
              child: Row(
                children: [
                  Icon(Icons.sort_by_alpha, size: 20),
                  SizedBox(width: 8),
                  Text('По названию'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: MaterialSort.byArticle,
              child: Row(
                children: [
                  Icon(Icons.numbers, size: 20),
                  SizedBox(width: 8),
                  Text('По артикулу (названию)'),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(width: 8),
        // Режим отображения
        IconButton(
          tooltip: _compactMode ? 'Режим карточек' : 'Компактный список',
          icon: Icon(_compactMode ? Icons.dashboard_outlined : Icons.view_list_outlined),
          onPressed: () => setState(() => _compactMode = !_compactMode),
        ),
        // Группировка
        IconButton(
          tooltip: _groupByCategory ? 'Отключить группировку' : 'Группировать по категориям',
          icon: Icon(_groupByCategory ? Icons.group_work : Icons.group_work_outlined),
          onPressed: () => setState(() => _groupByCategory = !_groupByCategory),
        ),
        ],
      ),
    );
  }

  /// Построение списка материалов с поддержкой группировки и компактного режима
  List<Widget> _buildMaterialSlivers(AppStore store, List<MaterialItem> items) {
    if (_groupByCategory) {
      final Map<String?, List<MaterialItem>> grouped = {};
      for (final item in items) {
        grouped.putIfAbsent(item.categoryId, () => []).add(item);
      }
      final sortedCategories = grouped.keys.toList()
        ..sort((a, b) {
          if (a == null) return 1;
          if (b == null) return -1;
          final nameA = store.materialCategoryById(a)?.name ?? '';
          final nameB = store.materialCategoryById(b)?.name ?? '';
          return nameA.compareTo(nameB);
        });

      final slivers = <Widget>[];
      for (var catIndex = 0; catIndex < sortedCategories.length; catIndex++) {
        final categoryId = sortedCategories[catIndex];
        final categoryItems = grouped[categoryId]!;
        final categoryName = categoryId == null
            ? 'Без категории'
            : store.materialCategoryById(categoryId)?.name ?? 'Неизвестно';
        slivers.add(SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, catIndex > 0 ? 16 : 12, 16, 8),
            child: Text(
              categoryName,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
        ));
        slivers.add(SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) => _buildMaterialItem(store, categoryItems[index]),
              childCount: categoryItems.length,
            ),
          ),
        ));
      }
      return slivers;
    }

    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, index) => _buildMaterialItem(store, items[index]),
            childCount: items.length,
          ),
        ),
      ),
    ];
  }

  Widget _buildMaterialItem(AppStore store, MaterialItem item) {
    final visible = _getFilteredAndSortedItems(store);
    final card = _compactMode
        ? _MaterialCompactCard(
            item: item,
            onPlus: () => _adjust(store, item, 1),
            onMinus: () => _adjust(store, item, -1),
            onEdit: () => _openEditor(store, item),
            onDelete: () => _delete(store, item),
            onLongPress: () => _showMaterialCardMenu(store, item, visible),
          )
        : _MaterialCard(
            item: item,
            categoryName: item.categoryId == null
                ? null
                : store.materialCategoryById(item.categoryId!)?.name,
            onPlus: () => _adjust(store, item, 1),
            onMinus: () => _adjust(store, item, -1),
            onEdit: () => _openEditor(store, item),
            onDelete: () => _delete(store, item),
            onLongPress: () => _showMaterialCardMenu(store, item, visible),
          );
    return RepaintBoundary(child: card);
  }

  /// Переключатель вкладок склада: Изделия / Склад материалов.
  Widget _warehouseTabs() {
    Widget tab(String label, int index) {
      final selected = _tabIndex == index;
      final scheme = Theme.of(context).colorScheme;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() {
            _tabIndex = index;
            _headerVisible.value = true;
          }),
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
        children: [tab('Изделия', 0), tab('Склад материалов', 1)],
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
    // Сбрасываем кэш после сохранения, чтобы гарантировать обновление списка изделий
    _cachedFinished = null;
    _cachedFinishedSource = null;
    _finishedCacheKey = '';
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

  bool _productInBranch(AppStore store, Product p, String branchId) {
    final ids = store.productCategoryDescendantIds(branchId)..add(branchId);
    return (p.categoryId != null && ids.contains(p.categoryId)) ||
        p.compatibleCategoryIds.any(ids.contains);
  }

  /// Кэшированный результат фильтрации/сортировки изделий.
  /// Пересчитывается только при смене данных в AppStore или фильтров.
  List<Product> _getFilteredAndSortedFinishedItems(AppStore store) {
    final key = '${_finishedSearch.text}|$_finishedFilter.index|'
        '${_finishedSort.index}|$_brandFilterId|$_modelFilterId|'
        '$_engineFilterId';
    if (_cachedFinished != null &&
        _cachedFinishedSource != null &&
        identical(_cachedFinishedSource, store.products) &&
        key == _finishedCacheKey) {
      return _cachedFinished!;
    }
    var items = store.products.where((p) {
      final query = _finishedSearch.text.trim().toLowerCase().replaceAll('#', '');
      if (query.isNotEmpty) {
        final compatCatNames = p.compatibleCategoryIds
            .map((id) => store.productCategoryById(id)?.name ?? '')
            .join(' ')
            .toLowerCase();
        if (!p.name.toLowerCase().contains(query) &&
            !p.article.toLowerCase().contains(query) &&
            !p.compatibilityTags.toLowerCase().contains(query) &&
            !compatCatNames.contains(query)) {
          return false;
        }
      }
      final branch = _engineFilterId ?? _modelFilterId ?? _brandFilterId;
      if (branch != null && !_productInBranch(store, p, branch)) return false;
      return true;
    }).toList();

    // Фильтры
    switch (_finishedFilter) {
      case ProductFilter.inStock:
        items = items.where((p) => p.stock > 0).toList();
        break;
      case ProductFilter.belowThreshold:
        items = items.where((p) => p.isLowFinished).toList();
        break;
      case ProductFilter.all:
      default:
        break;
    }

    // Сортировка
    switch (_finishedSort) {
      case ProductSort.inStockFirst:
        items.sort((a, b) {
          final aInStock = a.stock > 0 ? 0 : 1;
          final bInStock = b.stock > 0 ? 0 : 1;
          if (aInStock != bInStock) return aInStock.compareTo(bInStock);
          return a.sortOrder.compareTo(b.sortOrder);
        });
        break;
      case ProductSort.byName:
        items.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        break;
      case ProductSort.byArticle:
        items.sort((a, b) => a.article.compareTo(b.article));
        break;
    }

    _cachedFinished = items;
    _cachedFinishedSource = store.products;
    _finishedCacheKey = key;
    return items;
  }

  int _getCriticalFinishedCount(AppStore store) {
    return store.products.where((p) => p.minStock > 0 && p.stock < p.minStock).length;
  }

  /// Первая строка фильтров изделий (фиксированная высота, горизонтальный скролл).
  Widget _buildFinishedToolbar(AppStore store) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ChoiceChip(
            label: const Text('Все'),
            selected: _finishedFilter == ProductFilter.all,
            onSelected: (_) => setState(() => _finishedFilter = ProductFilter.all),
            tooltip: 'Показать все изделия',
          ),
          const SizedBox(width: 8),
          ChoiceChip(
            label: const Text('В наличии'),
            selected: _finishedFilter == ProductFilter.inStock,
            onSelected: (_) => setState(() => _finishedFilter = ProductFilter.inStock),
            tooltip: 'Только с остатком > 0',
          ),
          const SizedBox(width: 8),
          ChoiceChip(
            label: const Text('Ниже порога'),
            selected: _finishedFilter == ProductFilter.belowThreshold,
            onSelected: (_) => setState(() => _finishedFilter = ProductFilter.belowThreshold),
            tooltip: 'Только ниже мин. порога (minStock > 0)',
          ),
          const SizedBox(width: 12),
          PopupMenuButton<ProductSort>(
            tooltip: 'Сортировка',
            icon: const Icon(Icons.sort),
            onSelected: (value) => setState(() => _finishedSort = value),
            itemBuilder: (context) => const [
              PopupMenuItem(value: ProductSort.inStockFirst, child: Text('Сначала в наличии')),
              PopupMenuItem(value: ProductSort.byName, child: Text('По названию')),
              PopupMenuItem(value: ProductSort.byArticle, child: Text('По артикулу')),
            ],
          ),
          IconButton(
            tooltip: _finishedCompactMode ? 'Режим карточек' : 'Компактный список',
            icon: Icon(_finishedCompactMode ? Icons.dashboard_outlined : Icons.view_list_outlined),
            onPressed: () => setState(() => _finishedCompactMode = !_finishedCompactMode),
          ),
          IconButton(
            tooltip: _finishedGroupByCategory ? 'Отключить группировку' : 'Группировать по категориям',
            icon: Icon(_finishedGroupByCategory ? Icons.group_work : Icons.group_work_outlined),
            onPressed: () => setState(() => _finishedGroupByCategory = !_finishedGroupByCategory),
          ),
        ],
      ),
    );
  }

  /// Каскадный фильтр по категориям (Марка -> Модель -> Двигатель),
  /// фиксированная высота, горизонтальный скролл.
  Widget _buildFinishedCascadeFilters(AppStore store) {
    final brands = store.rootProductCategories;
    final models = _brandFilterId == null ? <ProductCategory>[] : store.productSubcategories(_brandFilterId);
    final engines = _modelFilterId == null ? <ProductCategory>[] : store.productSubcategories(_modelFilterId);
    // сброс невалидных значений (если дерево поменялось)
    final brandOk = _brandFilterId == null || brands.any((c) => c.id == _brandFilterId);
    final modelOk = _modelFilterId == null || models.any((c) => c.id == _modelFilterId);
    final engineOk = _engineFilterId == null || engines.any((c) => c.id == _engineFilterId);

    InputDecoration deco(String label) => InputDecoration(
          labelText: label,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        );

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 180,
            child: DropdownButtonFormField<String?>(
              value: brandOk ? _brandFilterId : null,
              isExpanded: true,
              decoration: deco('Марка'),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('Все марки')),
                ...brands.map((c) => DropdownMenuItem<String?>(value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis))),
              ],
              onChanged: (v) => setState(() {
                _brandFilterId = v;
                _modelFilterId = null;
                _engineFilterId = null;
              }),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 180,
            child: DropdownButtonFormField<String?>(
              value: modelOk ? _modelFilterId : null,
              isExpanded: true,
              decoration: deco('Модель'),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('Все модели')),
                ...models.map((c) => DropdownMenuItem<String?>(value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis))),
              ],
              onChanged: _brandFilterId == null ? null : (v) => setState(() {
                _modelFilterId = v;
                _engineFilterId = null;
              }),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 200,
            child: DropdownButtonFormField<String?>(
              value: engineOk ? _engineFilterId : null,
              isExpanded: true,
              decoration: deco('Двигатель'),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('Все двигатели')),
                ...engines.map((c) => DropdownMenuItem<String?>(value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis))),
              ],
              onChanged: _modelFilterId == null ? null : (v) => setState(() => _engineFilterId = v),
            ),
          ),
          if (_brandFilterId != null || _modelFilterId != null || _engineFilterId != null)
            TextButton.icon(
              onPressed: () => setState(() {
                _brandFilterId = null;
                _modelFilterId = null;
                _engineFilterId = null;
              }),
              icon: const Icon(Icons.close, size: 18),
              label: const Text('Все марки'),
            ),
        ],
      ),
    );
  }

  List<Widget> _buildFinishedSlivers(AppStore store) {
    final items = _getFilteredAndSortedFinishedItems(store);
    final criticalCount = _getCriticalFinishedCount(store);
    final scheme = Theme.of(context).colorScheme;
    return [
      if (criticalCount > 0)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: scheme.error.withValues(alpha: 0.5)),
              ),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: scheme.error),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Изделий ниже порога: $criticalCount',
                      style: TextStyle(color: scheme.onErrorContainer),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _checkLowFinished(store),
                    child: const Text('Подробнее'),
                  ),
                ],
              ),
            ),
          ),
        ),
      if (items.isEmpty)
        const SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyState(
            icon: Icons.inventory_2_outlined,
            title: 'Изделий пока нет',
            subtitle: 'Добавьте изделие в каталоге или на складе — оно появится здесь с остатком.',
          ),
        )
      else
        ..._buildFinishedSliversList(store, items),
      const SliverToBoxAdapter(child: SizedBox(height: 96)),
    ];
  }

  Future<void> _checkLowFinished(AppStore store) async {
    final names = store.products
        .where((p) => p.minStock > 0 && p.stock < p.minStock)
        .map((p) => p.name)
        .toList();
    if (names.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Все позиции в норме — изделий ниже порога нет'),
        ),
      );
      return;
    }
    await AlertController.instance.showLowStock(names, store.settings);
  }

  /// Открывает диалог выбора существующих изделий из каталога для пополнения остатка.
  /// После выбора изделия и количества вызывает adjustProductStock и обновляет список.
  Future<void> _pickFinishedFromCatalog(AppStore store) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => _FinishedStockPickerDialog(store: store),
    );
    if (result == true && mounted) {
      await store.reload();
      _cachedFinished = null;
      _cachedFinishedSource = null;
      _finishedCacheKey = '';
      setState(() {});
    }
  }

  List<Widget> _buildFinishedSliversList(AppStore store, List<Product> items) {
    if (_finishedGroupByCategory) {
      final Map<String?, List<Product>> grouped = {};
      for (final item in items) {
        final catId = item.compatibleCategoryIds.isNotEmpty
            ? item.compatibleCategoryIds.first
            : item.categoryId;
        grouped.putIfAbsent(catId, () => []).add(item);
      }
      final sortedCategories = grouped.keys.toList()
        ..sort((a, b) {
          if (a == null) return 1;
          if (b == null) return -1;
          final nameA = store.productCategoryById(a)?.name ?? '';
          final nameB = store.productCategoryById(b)?.name ?? '';
          return nameA.compareTo(nameB);
        });
      final slivers = <Widget>[];
      for (var catIndex = 0; catIndex < sortedCategories.length; catIndex++) {
        final categoryId = sortedCategories[catIndex];
        final categoryItems = grouped[categoryId]!;
        final categoryName = categoryId == null
            ? 'Без категории'
            : store.productCategoryById(categoryId)?.name ?? 'Неизвестно';
        slivers.add(SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, catIndex > 0 ? 16 : 12, 16, 8),
            child: Text(
              categoryName,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
        ));
        slivers.add(SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) => _buildFinishedItem(store, categoryItems[index]),
              childCount: categoryItems.length,
            ),
          ),
        ));
      }
      return slivers;
    }

    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, index) => _buildFinishedItem(store, items[index]),
            childCount: items.length,
          ),
        ),
      ),
    ];
  }

  Widget _buildFinishedItem(AppStore store, Product product) {
    final visible = _getFilteredAndSortedFinishedItems(store);
    final card = _finishedCompactMode
        ? _FinishedCompactCard(
            product: product,
            onPlus: () => _adjustFinished(store, product, 1),
            onMinus: () => _adjustFinished(store, product, -1),
            onLongPress: () => _showFinishedCardMenu(store, product, visible),
          )
        : _FinishedCard(
            product: product,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ProductDetailScreen(productId: product.id),
              ),
            ),
            onPlus: () => _adjustFinished(store, product, 1),
            onMinus: () => _adjustFinished(store, product, -1),
            onLongPress: () => _showFinishedCardMenu(store, product, visible),
          );
    return RepaintBoundary(child: card);
  }

  bool _isQueryEmpty(AppStore store) {
    return _search.text.trim().isEmpty;
  }
}

/// Фильтры для материалов
enum MaterialFilter { all, inStock, belowThreshold }

/// Сортировка материалов
enum MaterialSort { inStockFirst, byName, byArticle }

/// Фильтры для изделий
enum ProductFilter { all, inStock, belowThreshold }

/// Сортировка изделий
enum ProductSort { inStockFirst, byName, byArticle }

/// Чип категории для горизонтального списка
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

/// Компактная карточка материала (для режима "Компактный список")
class _MaterialCompactCard extends StatelessWidget {
  final MaterialItem item;
  final VoidCallback onPlus;
  final VoidCallback onMinus;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onLongPress;

  const _MaterialCompactCard({
    required this.item,
    required this.onPlus,
    required this.onMinus,
    required this.onEdit,
    required this.onDelete,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final low = item.isLow;
    final scheme = Theme.of(context).colorScheme;

    return Card(
      color: low ? _whLowCard(context) : null,
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: low ? scheme.error : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              if (item.photos.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: StoredImage(
                      fileName: item.photos.first,
                      folder: PhotoService.materialPhotosDirName,
                      fit: BoxFit.cover,
                    ),
                  ),
                )
              else
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    low ? Icons.warning_amber_rounded : Icons.inventory_2_outlined,
                    color: low ? scheme.error : scheme.primary,
                    size: 22,
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: low ? scheme.error : scheme.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (item.categoryId != null)
                      Text(
                        'Категория: ${item.categoryId}',
                        style: TextStyle(fontSize: 10, color: _whSecondaryText(context)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              // Кнопки +/- в одну строку
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.remove_rounded, size: 20),
                    tooltip: 'Списать',
                    color: scheme.error,
                    onPressed: onMinus,
                    padding: const EdgeInsets.all(8),
                    constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add_rounded, size: 20),
                    tooltip: 'Пополнить',
                    color: _whPlus(context),
                    onPressed: onPlus,
                    padding: const EdgeInsets.all(8),
                    constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Действия',
                    icon: Icon(Icons.more_vert, color: _whMutedIcon(context)),
                    onSelected: (value) {
                      switch (value) {
                        case 'edit':
                          // onEdit вызывается через колбэк, но здесь нет доступа
                          break;
                        case 'delete':
                          // onDelete вызывается через колбэк
                          break;
                      }
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(Icons.edit_outlined, size: 20),
                            SizedBox(width: 8),
                            Text('Редактировать'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(Icons.delete_outline, size: 20, color: scheme.error),
                            const SizedBox(width: 8),
                            Text('Удалить', style: TextStyle(color: scheme.error)),
                          ],
                        ),
                      ),
                    ],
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

/// Карточка изделия (вкладка «Изделия»)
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
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: low ? _whLowCard(context) : null,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: low ? scheme.error : Colors.transparent,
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
                      color: low ? scheme.error : scheme.primary,
                    ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          product.name,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (product.article.isNotEmpty)
                          Text(
                            'Арт. ${product.article}',
                            style: TextStyle(
                              fontSize: 12,
                              color: _whSecondaryText(context),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: _whMutedIcon(context)),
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
                        foregroundColor: scheme.error,
                        iconColor: scheme.error,
                        side: BorderSide(
                          color: scheme.error,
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
                        foregroundColor: _whPlus(context),
                        iconColor: _whPlus(context),
                        side: BorderSide(
                          color: _whPlus(context),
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

/// Компактная карточка изделия (для режима "Компактный список")
class _FinishedCompactCard extends StatelessWidget {
  final Product product;
  final VoidCallback onPlus;
  final VoidCallback onMinus;
  final VoidCallback onLongPress;

  const _FinishedCompactCard({
    required this.product,
    required this.onPlus,
    required this.onMinus,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final low = product.isLowFinished;
    final scheme = Theme.of(context).colorScheme;

    return Card(
      color: low ? _whLowCard(context) : null,
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: low ? scheme.error : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              if (product.photos.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: StoredImage(
                      fileName: product.photos.first,
                      fit: BoxFit.cover,
                    ),
                  ),
                )
              else
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    low ? Icons.warning_amber_rounded : Icons.precision_manufacturing_outlined,
                    color: low ? scheme.error : scheme.primary,
                    size: 22,
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: low ? scheme.error : scheme.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (product.article.isNotEmpty)
                      Text(
                        'Арт. ${product.article}',
                        style: TextStyle(fontSize: 10, color: _whSecondaryText(context)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              // Кнопки +/- в одну строку
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.remove_rounded, size: 20),
                    tooltip: 'Списать',
                    color: scheme.error,
                    onPressed: onMinus,
                    padding: const EdgeInsets.all(8),
                    constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add_rounded, size: 20),
                    tooltip: 'Пополнить',
                    color: _whPlus(context),
                    onPressed: onPlus,
                    padding: const EdgeInsets.all(8),
                    constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Действия',
                    icon: Icon(Icons.more_vert, color: _whMutedIcon(context)),
                    onSelected: (value) {
                      // Actions handled by parent
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(Icons.edit_outlined, size: 20),
                            SizedBox(width: 8),
                            Text('Редактировать'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(Icons.delete_outline, size: 20, color: scheme.error),
                            const SizedBox(width: 8),
                            Text('Удалить', style: TextStyle(color: scheme.error)),
                          ],
                        ),
                      ),
                    ],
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

/// Миниатюра фото материала. При отсутствии фото — нейтральная иконка.
/// Нажатие открывает фото на весь экран.
class _MaterialPhotoThumb extends StatelessWidget {
  final List<String> photos;
  final bool low;

  const _MaterialPhotoThumb({required this.photos, required this.low});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = scheme.primary;
    final hasPhoto = photos.isNotEmpty;
    final thumb = Container(
      width: 52,
      height: 52,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: low ? scheme.error : accent.withValues(alpha: 0.35),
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
              color: low ? scheme.error : accent,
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
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onLongPress: onLongPress,
      child: Card(
        color: low ? _whLowCard(context) : null,
        margin: const EdgeInsets.symmetric(vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: low ? scheme.error : Colors.transparent,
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
                            style: TextStyle(
                              color: _whSecondaryText(context),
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
                        foregroundColor: scheme.error,
                        iconColor: scheme.error,
                        side: BorderSide(
                          color: scheme.error,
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
                        foregroundColor: _whPlus(context),
                        iconColor: _whPlus(context),
                        side: BorderSide(
                          color: _whPlus(context),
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

  /// Диалог выбора существующих изделий из каталога для пополнения остатка на складе.
  /// Поиск по названию и артикулу (несколько слов, без регистра, цифры без #),
  /// сортировка (совместно с поиском), надпись «Ничего не найдено».
  class _FinishedStockPickerDialog extends StatefulWidget {
    final AppStore store;

    const _FinishedStockPickerDialog({required this.store});

    @override
    State<_FinishedStockPickerDialog> createState() => _FinishedStockPickerDialogState();
  }

  class _FinishedStockPickerDialogState extends State<_FinishedStockPickerDialog> {
    final _search = TextEditingController();
    int _sortMode = 0; // 0: название А→Я, 1: название Я→А, 2: артикул ↑, 3: артикул ↓, 4: наличие сначала

    @override
    void dispose() {
      _search.dispose();
      super.dispose();
    }

    /// Фильтрация и сортировка изделий по поисковому запросу.
    List<Product> _filteredSorted(AppStore store) {
      final query = _search.text.trim();
      var items = store.products.toList();

      if (query.isNotEmpty) {
        final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
        if (words.isNotEmpty) {
          items = items.where((p) {
            final haystack = '${p.name} ${p.article}'.toLowerCase();
            return words.every((w) => haystack.contains(w));
          }).toList();
        }
      }

      switch (_sortMode) {
        case 0: // Название (А → Я)
          items.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
          break;
        case 1: // Название (Я → А)
          items.sort((a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()));
          break;
        case 2: // Артикул (возрастание)
          items.sort((a, b) {
            final aa = a.article.isEmpty ? '\uFFFF' : a.article;
            final bb = b.article.isEmpty ? '\uFFFF' : b.article;
            return aa.compareTo(bb);
          });
          break;
        case 3: // Артикул (убывание)
          items.sort((a, b) {
            final aa = a.article.isEmpty ? '' : a.article;
            final bb = b.article.isEmpty ? '' : b.article;
            return bb.compareTo(aa);
          });
          break;
        case 4: // Наличие (сначала в наличии)
          items.sort((a, b) {
            final ha = a.stock > 0 ? 0 : 1;
            final hb = b.stock > 0 ? 0 : 1;
            if (ha != hb) return ha.compareTo(hb);
            return a.name.toLowerCase().compareTo(b.name.toLowerCase());
          });
          break;
      }
      return items;
    }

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
      if (selected != null && selected != _sortMode) {
        setState(() => _sortMode = selected);
      }
    }

    @override
    Widget build(BuildContext context) {
      final scheme = Theme.of(context).colorScheme;
      final items = _filteredSorted(widget.store);
      final hasQuery = _search.text.trim().isNotEmpty;

      return AlertDialog(
        backgroundColor: AppThemeCard.color(
          AppThemeKind.values[widget.store.settings.themeIndex % AppThemeKind.values.length],
        ),
        title: const Text('Выберите изделие из каталога'),
        contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Строка поиска
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Поиск по названию или артикулу...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: hasQuery
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 20),
                          tooltip: 'Очистить',
                          onPressed: () {
                            _search.clear();
                            setState(() {});
                          },
                        )
                      : null,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
              const SizedBox(height: 10),
              // Кнопка сортировки
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _pickSortMode,
                  icon: const Icon(Icons.sort, size: 18),
                  label: Text(_sortLabel(_sortMode)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    textStyle: const TextStyle(fontSize: 13),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // Список изделий
              SizedBox(
                height: 400,
                child: items.isEmpty
                    ? Center(
                        child: Text(
                          'Ничего не найдено',
                          style: TextStyle(
                            color: scheme.onSurface.withValues(alpha: 0.6),
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final p = items[index];
                          return ListTile(
                            dense: true,
                            leading: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: SizedBox.fromSize(
                                size: const Size(44, 44),
                                child: p.photos.isNotEmpty
                                    ? StoredImage(
                                        fileName: p.photos.first,
                                        fit: BoxFit.cover,
                                      )
                                    : Container(
                                        color: scheme.surfaceContainerHighest,
                                        child: Icon(
                                          Icons.precision_manufacturing_outlined,
                                          color: scheme.onSurface.withValues(alpha: 0.38),
                                          size: 22,
                                        ),
                                      ),
                              ),
                            ),
                            title: Text(
                              p.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              p.article.isNotEmpty ? 'Арт. ${p.article}' : '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurface.withValues(alpha: 0.65),
                              ),
                            ),
                            trailing: Text(
                              '${fmt(p.stock)} шт',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: p.stock > 0 ? scheme.primary : scheme.error,
                              ),
                            ),
                            onTap: () async {
                              Navigator.pop(context);
                              final amount = await showDialog<double?>(
                                context: context,
                                builder: (dialogContext) => _AdjustProductDialog(
                                  delta: 1,
                                  productName: p.name,
                                  currentStock: p.stock,
                                ),
                              );
                              if (amount == null || amount == 0 || !mounted) return;
                              await widget.store.adjustProductStock(p.id, amount);
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Поступление: +${fmt(amount)} шт — ${p.name}',
                                  ),
                                ),
                              );
                              setState(() {});
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Закрыть'),
          ),
        ],
      );
    }
  }

class _ChipInfo extends StatelessWidget {
  final String label;
  final String value;

  const _ChipInfo({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Text.rich(
      TextSpan(
        text: '$label: ',
        style: TextStyle(color: _whSecondaryText(context), fontSize: 13),
        children: [
          TextSpan(
            text: value,
            style: TextStyle(
              color: scheme.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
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