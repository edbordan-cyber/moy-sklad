import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../models/material_item.dart';
import '../models/product.dart';
import '../models/product_category.dart';
import '../services/photo_service.dart';
import '../theme.dart';
import '../utils.dart';
import 'catalog_stock_picker_dialog.dart';
import 'folder_icon.dart';
import 'product_category_editor.dart';
import 'product_detail_screen.dart';
import 'product_editor_screen.dart';
import 'product_helpers.dart';
import 'widgets.dart';

/// Единый стиль для кнопок добавления в одном ряду каталога.
ButtonStyle catalogActionButtonStyle(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return OutlinedButton.styleFrom(
    foregroundColor: scheme.primary,
    iconColor: scheme.primary,
    side: BorderSide(color: scheme.outline.withValues(alpha: 0.5)),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
  );
}

/// Каталог изделий: многоуровневые папки (Марка → Модель → Год → Варианты).
/// На главном экране — только корневые папки и изделия без папки;
/// внутри папки — её подпапки и её изделия. Поиск — по всему каталогу.
class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key});

  @override
  State<CatalogScreen> createState() => CatalogScreenState();
}

/// Публичное состояние каталога: AppShell обращается к handleBack()
/// при системной кнопке «Назад».
class CatalogScreenState extends State<CatalogScreen> {
  final _search = TextEditingController();
  String? _currentCategoryId; // null = корень каталога

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Поиск по частичному совпадению; спецсимвол «#» в запросе игнорируется,
  /// поэтому артикул находится и без него (например, «DP-101» и «#DP-101»).
  String get _query => _search.text.trim().toLowerCase().replaceAll('#', '');
  bool get _searching => _query.isNotEmpty;

  /// Обработка системной кнопки «Назад»:
  /// активный поиск → закрыть поиск; папка открыта → уровень выше.
  /// Возвращает true, если нажатие обработано внутри каталога.
  bool handleBack() {
    if (_searching) {
      _search.clear();
      setState(() {});
      return true;
    }
    if (_currentCategoryId != null) {
      _goUp(context.read<AppStore>());
      return true;
    }
    return false;
  }

  ProductCategory? _current(AppStore store) => _currentCategoryId == null
      ? null
      : store.productCategoryById(_currentCategoryId!);

  List<ProductCategory> _path(AppStore store) {
    final cat = _current(store);
    return cat == null ? const [] : store.productCategoryPath(cat);
  }

  /// Открыть папку: из результатов поиска сразу проваливаемся внутрь,
  /// сбрасывая поисковую строку, чтобы стали видны хлебные крошки и «Назад».
  void _openFolder(String id) {
    _search.clear();
    setState(() => _currentCategoryId = id);
  }

  void _goUp(AppStore store) {
    final cat = _current(store);
    setState(() => _currentCategoryId = cat?.parentId);
  }

  Future<void> _openEditor(AppStore store, Product? product) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => ProductEditorScreen(
          product: product,
          initialCategoryId: product == null ? _currentCategoryId : null,
        ),
      ),
    );
    if (saved == true && mounted) await store.reload();
  }

  void _openDetail(Product product) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProductDetailScreen(productId: product.id),
      ),
    );
  }

  /// Кнопка «Добавить изделие» внутри папки: выбор существующих позиций
  /// со склада (только привязка) или создание новой позиции вручную.
  Future<void> _addProductInFolder() async {
    final store = context.read<AppStore>();
    final folderId = _currentCategoryId;
    if (folderId == null) {
      await _openEditor(store, null);
      return;
    }
    final result = await showCatalogStockPicker(
      context: context,
      categoryId: folderId,
    );
    if (result == null || !mounted) return;
    if (result.createManually) {
      await _openEditor(store, null);
      return;
    }
    if (result.productIds.isEmpty && result.materialIds.isEmpty) return;
    await store.linkProductsToCategory(result.productIds, folderId);
    await store.linkMaterialsToCategory(result.materialIds, folderId);
  }

  Future<void> _addFolderHere(AppStore store) async {
    await showProductCategoryForm(context, store, parentId: _currentCategoryId);
  }

  Future<void> _moveFolder(AppStore store, ProductCategory cat) async {
    final excluded = store.productCategoryDescendantIds(cat.id)..add(cat.id);
    // (confirmed, newParentId): null = диалог закрыт без выбора.
    final result = await showDialog<(bool, String?)>(
      context: context,
      builder: (dialogContext) {
        String? selected = cat.parentId;
        return StatefulBuilder(
          builder: (ctx, setDlg) => AlertDialog(
            title: Text('Переместить «${cat.name}»'),
            content: SizedBox(
              width: double.maxFinite,
              child: ListView(
                shrinkWrap: true,
                children: [
                  RadioListTile<String?>(
                    title: const Text('Корень каталога'),
                    value: null,
                    groupValue: selected,
                    onChanged: (v) => setDlg(() => selected = v),
                  ),
                  ...store
                      .productCategoriesTreeOrder()
                      .where((c) => !excluded.contains(c.id))
                      .map(
                        (c) => RadioListTile<String?>(
                          title: Text(
                            '${'  ' * store.productCategoryDepth(c)}${c.name}',
                          ),
                          value: c.id,
                          groupValue: selected,
                          onChanged: (v) => setDlg(() => selected = v),
                        ),
                      ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, (false, null)),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, (true, selected)),
                child: const Text('Переместить'),
              ),
            ],
          ),
        );
      },
    );
    if (result == null || !result.$1) return;
    final target = result.$2;
    if (target == cat.parentId) return;
    final newParent = target == null ? null : store.productCategoryById(target);
    final newLevel = target == null
        ? 0
        : store.productCategoryDepth(newParent!) + 1;
    await store.saveProductCategory(
      cat.copyWith(
        parentId: target,
        level: newLevel,
        clearParent: target == null,
      ),
    );
  }

  Future<void> _deleteFolder(AppStore store, ProductCategory cat) async {
    final subfolders = store.productSubcategories(cat.id).length;
    final items = store.productsInSubtree(cat.id);
    final ok = await confirmAction(
      context,
      title: 'Удалить папку?',
      message: subfolders > 0 || items > 0
          ? 'Папка «${cat.name}» содержит подпапок: $subfolders, изделий: $items. '
                'Все они будут удалены из папки, а изделия останутся в каталоге без папки.'
          : 'Папка «${cat.name}» будет удалена.',
      confirmLabel: 'Удалить',
      danger: true,
    );
    if (!ok || !mounted) return;
    await store.deleteProductCategory(cat.id);
    if (_currentCategoryId == cat.id && mounted) {
      setState(() => _currentCategoryId = cat.parentId);
    }
  }

  Future<void> _showFolderCardMenu(AppStore store, ProductCategory cat) async {
    HapticFeedback.mediumImpact();
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('«${cat.name}»'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(
                Icons.drive_file_move_outlined,
                color: Colors.greenAccent,
              ),
              title: const Text('Переместить'),
              onTap: () => Navigator.pop(dialogContext, 'move'),
            ),
            ListTile(
              leading: const Icon(
                Icons.delete_outline_rounded,
                color: Colors.redAccent,
              ),
              title: const Text(
                'Удалить',
                style: TextStyle(color: Colors.redAccent),
              ),
              onTap: () => Navigator.pop(dialogContext, 'delete'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Отмена'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (action == 'move') {
      await _moveCategoryToFolder(store, cat);
    } else if (action == 'delete') {
      await _deleteFolder(store, cat);
    }
  }

  Future<void> _showProductCardMenu(AppStore store, Product product) async {
    HapticFeedback.mediumImpact();
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('«${product.name}»'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(
                Icons.drive_file_move_outlined,
                color: Colors.greenAccent,
              ),
              title: const Text('Переместить'),
              onTap: () => Navigator.pop(dialogContext, 'move'),
            ),
            ListTile(
              leading: const Icon(
                Icons.delete_outline_rounded,
                color: Colors.redAccent,
              ),
              title: const Text(
                'Удалить',
                style: TextStyle(color: Colors.redAccent),
              ),
              onTap: () => Navigator.pop(dialogContext, 'delete'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Отмена'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (action == 'move') {
      await _moveProductToFolder(store, product);
    } else if (action == 'delete') {
      // Внутри папки: удаляем ТОЛЬКО привязку к этой папке. Сам товар,
      // его остатки, цены и данные во вкладке «Изделия» остаются.
      if (_currentCategoryId != null) {
        final ok = await confirmAction(
          context,
          title: 'Убрать из папки?',
          message:
              '«${product.name}» будет убрано из этой папки каталога. Товар останется на складе в разделе "Изделия".',
          confirmLabel: 'Убрать из папки',
          danger: false,
        );
        if (!ok || !mounted) return;
        await _removeProductFromFolder(store, product);
      } else {
        // Вне папки (поиск, корень) — полное удаление с подтверждением.
        await _deleteProductFromCatalog(store, product);
      }
    }
  }

  /// Убирает изделие только из текущей открытой папки.
  /// Само изделие, калькуляция, фото и остальные привязки остаются в базе.
  Future<void> _removeProductFromFolder(AppStore store, Product product) async {
    final currentId = _currentCategoryId;
    if (currentId == null) return;

    final isPrimary = product.categoryId == currentId;
    final isInCompat = product.compatibleCategoryIds.contains(currentId);
    if (!isPrimary && !isInCompat) return;

    final newCategoryId = isPrimary ? null : product.categoryId;
    final newCompatIds = isInCompat
        ? product.compatibleCategoryIds.where((id) => id != currentId).toList()
        : product.compatibleCategoryIds;

    await store.saveProduct(
      product.copyWith(
        categoryId: newCategoryId,
        clearCategory: isPrimary,
        compatibleCategoryIds: newCompatIds,
      ),
    );
  }

  /// Убирает привязку материала только из текущей папки каталога.
  /// Материал, его остатки на складе и привязки к другим папкам не меняются.
  Future<void> _unlinkMaterialFromFolder(
    AppStore store,
    MaterialItem material,
  ) async {
    final currentId = _currentCategoryId;
    if (currentId == null) return;
    final ok = await confirmAction(
      context,
      title: 'Убрать из папки?',
      message:
          '«${material.name}» будет убрано из этой папки каталога. Материал останется на складе в разделе "Склад материалов" и в других папках.',
      confirmLabel: 'Убрать из папки',
      danger: false,
    );
    if (!ok || !mounted) return;
    await store.unlinkMaterialFromCategory(material.id, currentId);
  }

  Future<void> _showMaterialCardMenu(
    AppStore store,
    MaterialItem material,
  ) async {
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('«${material.name}»'),
        content: const Text('Материал со склада, привязанный к этой папке.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Отмена'),
          ),
          TextButton.icon(
            onPressed: () => Navigator.pop(dialogContext, 'unlink'),
            icon: const Icon(Icons.link_off),
            label: const Text('Убрать из папки'),
          ),
        ],
      ),
    );
    if (action == 'unlink' && mounted) {
      await _unlinkMaterialFromFolder(store, material);
    }
  }

  /// Диалог выбора целевой папки. Исключает саму перемещаемую папку и всех
  /// её потомков, чтобы предотвратить зацикливание.
  Future<void> _moveCategoryToFolder(
    AppStore store,
    ProductCategory cat,
  ) async {
    final excluded = store.productCategoryDescendantIds(cat.id)..add(cat.id);
    String? selected = cat.parentId;
    final result = await showDialog<(bool, String?)>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (ctx, setDlg) => AlertDialog(
            title: Text('Переместить «${cat.name}»'),
            content: SizedBox(
              width: double.maxFinite,
              child: ListView(
                shrinkWrap: true,
                children: [
                  RadioListTile<String?>(
                    title: const Text('Корневой каталог'),
                    value: null,
                    groupValue: selected,
                    onChanged: (v) => setDlg(() => selected = v),
                  ),
                  ...store
                      .productCategoriesTreeOrder()
                      .where((c) => !excluded.contains(c.id))
                      .map(
                        (c) => RadioListTile<String?>(
                          title: Text(
                            '${'  ' * store.productCategoryDepth(c)}${c.name}',
                          ),
                          value: c.id,
                          groupValue: selected,
                          onChanged: (v) => setDlg(() => selected = v),
                        ),
                      ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, (false, null)),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, (true, selected)),
                child: const Text('Переместить'),
              ),
            ],
          ),
        );
      },
    );
    if (result == null || !result.$1 || !mounted) return;
    final target = result.$2;
    if (target == cat.parentId) return;
    final newParent = target == null ? null : store.productCategoryById(target);
    final newLevel = target == null
        ? 0
        : store.productCategoryDepth(newParent!) + 1;
    await store.saveProductCategory(
      cat.copyWith(
        parentId: target,
        level: newLevel,
        clearParent: target == null,
      ),
    );
    if (_currentCategoryId == cat.id && mounted) {
      setState(() => _currentCategoryId = target);
    }
  }

  Future<void> _moveProductToFolder(AppStore store, Product product) async {
    String? selected = product.categoryId;
    final result = await showDialog<(bool, String?)>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (ctx, setDlg) => AlertDialog(
            title: Text('Переместить «${product.name}»'),
            content: SizedBox(
              width: double.maxFinite,
              child: ListView(
                shrinkWrap: true,
                children: [
                  RadioListTile<String?>(
                    title: const Text('Корневой каталог (без папки)'),
                    value: null,
                    groupValue: selected,
                    onChanged: (v) => setDlg(() => selected = v),
                  ),
                  ...store.productCategoriesTreeOrder().map(
                    (c) => RadioListTile<String?>(
                      title: Text(
                        '${'  ' * store.productCategoryDepth(c)}${c.name}',
                      ),
                      value: c.id,
                      groupValue: selected,
                      onChanged: (v) => setDlg(() => selected = v),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, (false, null)),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, (true, selected)),
                child: const Text('Переместить'),
              ),
            ],
          ),
        );
      },
    );
    if (result == null || !result.$1 || !mounted) return;
    final target = result.$2;
    if (target == product.categoryId) return;
    await store.saveProduct(
      product.copyWith(categoryId: target, clearCategory: target == null),
    );
  }

  Future<void> _deleteProductFromCatalog(
    AppStore store,
    Product product,
  ) async {
    final ok = await confirmAction(
      context,
      title: 'Удалить изделие?',
      message: '«${product.name}» будет удалено вместе с калькуляцией и фото.',
      confirmLabel: 'Удалить',
      danger: true,
    );
    if (!ok || !mounted) return;
    await store.deleteProduct(product);
  }

  Widget _breadcrumbs(AppStore store) {
    final path = _path(store);
    final scheme = Theme.of(context).colorScheme;
    final segments = <Widget>[
      GestureDetector(
        onTap: () => setState(() => _currentCategoryId = null),
        child: Text(
          'Каталог',
          style: TextStyle(
            fontSize: 14,
            fontWeight: path.isEmpty ? FontWeight.w700 : FontWeight.w500,
            color: path.isEmpty
                ? scheme.primary
                : scheme.onSurface.withValues(alpha: 0.65),
          ),
        ),
      ),
    ];
    for (var i = 0; i < path.length; i++) {
      final cat = path[i];
      final isLast = i == path.length - 1;
      segments.addAll([
        Icon(
          Icons.chevron_right,
          size: 16,
          color: scheme.onSurface.withValues(alpha: 0.5),
        ),
        GestureDetector(
          onTap: isLast ? null : () => _openFolder(cat.id),
          child: Text(
            cat.name,
            style: TextStyle(
              fontSize: 14,
              fontWeight: isLast ? FontWeight.w700 : FontWeight.w500,
              color: isLast
                  ? scheme.primary
                  : scheme.onSurface.withValues(alpha: 0.65),
            ),
          ),
        ),
      ]);
    }
    return Row(
      children: [
        if (path.isNotEmpty)
          IconButton(
            icon: const Icon(Icons.arrow_back_ios_new, size: 20),
            onPressed: () => _goUp(store),
            tooltip: 'Назад',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          ),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: segments),
          ),
        ),
      ],
    );
  }

  Widget _folderTile(
    AppStore store,
    ProductCategory cat, {
    bool showDragHandle = false,
    int? dragIndex,
    VoidCallback? onLongPress,
  }) {
    final themeKind = AppThemeKind
        .values[store.settings.themeIndex % AppThemeKind.values.length];
    final subCount = store.productSubcategories(cat.id).length;
    final directItems = store.productsInCategory(cat.id) +
        store.materialsInCategory(cat.id);
    final totalItems = store.productsInSubtree(cat.id) +
        store.materialsInSubtree(cat.id);
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: cat.colorValue != null
            ? LinearGradient(
                begin: AppTheme.gradientAlignment(
                  store.settings.gradientDirection,
                ).$1,
                end: AppTheme.gradientAlignment(
                  store.settings.gradientDirection,
                ).$2,
                colors: [
                  _darkenColor(Color(cat.colorValue!), 0.45),
                  _darkenColor(Color(cat.colorValue!), 0.8),
                ],
              )
            : AppTheme.gradient(
                themeKind,
                direction: store.settings.gradientDirection,
                startColor: store.settings.gradientStartColor,
                endColor: store.settings.gradientEndColor,
              ),
        border: Border.all(color: scheme.outline.withValues(alpha: 0.25)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _openFolder(cat.id),
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              if (showDragHandle && dragIndex != null)
                ReorderableDragStartListener(
                  index: dragIndex,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Icon(
                      Icons.drag_handle_rounded,
                      color: Colors.white.withValues(alpha: 0.8),
                      size: 22,
                    ),
                  ),
                ),
              if (cat.photo != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 84,
                    height: 56,
                    child: StoredImage(
                      fileName: cat.photo!,
                      folder: PhotoService.categoryPhotosDirName,
                      fit: BoxFit.cover,
                    ),
                  ),
                )
              else
                FolderIcon(
                  iconKey: cat.icon,
                  colorValue: cat.colorValue,
                  settings: store.settings,
                  size: 52,
                ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cat.name,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      subCount > 0
                          ? 'Подпапок: $subCount • Изделий: $totalItems'
                          : 'Изделий: $directItems',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.75),
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Действия',
                icon: const Icon(Icons.more_horiz, color: Colors.white70),
                color: Theme.of(context).colorScheme.surface
                    .withValues(alpha: 0.96),
                elevation: 10,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
                ),
                onSelected: (value) async {
                  switch (value) {
                    case 'open':
                      _openFolder(cat.id);
                    case 'edit':
                      await showProductCategoryForm(
                        context,
                        store,
                        category: cat,
                      );
                    case 'up':
                      await store.moveProductCategory(cat.id, -1);
                    case 'down':
                      await store.moveProductCategory(cat.id, 1);
                    case 'move':
                      await _moveFolder(store, cat);
                    case 'delete':
                      await _deleteFolder(store, cat);
                  }
                },
                itemBuilder: (menuContext) {
                  final c = Theme.of(menuContext).colorScheme;
                  Widget row(IconData icon, String text, {Color? color}) => Row(
                    children: [
                      Icon(icon, size: 20, color: color ?? c.onSurface),
                      const SizedBox(width: 12),
                      Text(
                        text,
                        style: TextStyle(
                          color: color ?? c.onSurface,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  );
                  return [
                    PopupMenuItem(
                      value: 'open',
                      child: row(Icons.folder_open_rounded, 'Открыть'),
                    ),
                    PopupMenuItem(
                      value: 'edit',
                      child: row(Icons.edit_outlined, 'Редактировать'),
                    ),
                    const PopupMenuDivider(height: 8),
                    PopupMenuItem(
                      value: 'up',
                      child: row(
                        Icons.arrow_upward_rounded,
                        'Переместить вверх',
                      ),
                    ),
                    PopupMenuItem(
                      value: 'down',
                      child: row(
                        Icons.arrow_downward_rounded,
                        'Переместить вниз',
                      ),
                    ),
                    PopupMenuItem(
                      value: 'move',
                      child: row(
                        Icons.drive_file_move_outlined,
                        'Переместить в...',
                      ),
                    ),
                    const PopupMenuDivider(height: 8),
                    PopupMenuItem(
                      value: 'delete',
                      child: row(
                        Icons.delete_outline_rounded,
                        'Удалить',
                        color: Colors.redAccent,
                      ),
                    ),
                  ];
                },
              ),
              const Icon(Icons.chevron_right, color: Colors.white54),
            ],
          ),
        ),
      ),
    );
  }

  Widget _searchResults(AppStore store) {
    final q = _query;
    final matchedFolders = store.productCategories.where((c) {
      final pathNames = store
          .productCategoryPath(c)
          .map((e) => e.name)
          .join(' ');
      return c.name.toLowerCase().contains(q) ||
          pathNames.toLowerCase().contains(q);
    }).toList();
    final matchedProducts = store.products.where((p) {
      final pathNames = p.categoryId == null
          ? ''
          : store
                .productCategoryPath(store.productCategoryById(p.categoryId!)!)
                .map((e) => e.name)
                .join(' ');
      final compatCatNames = p.compatibleCategoryIds
          .map((id) => store.productCategoryById(id)?.name ?? '')
          .join(' ');
      final compatTagText = p.compatibilityTags.toLowerCase();
      return p.name.toLowerCase().contains(q) ||
          p.article.toLowerCase().contains(q) ||
          p.description.toLowerCase().contains(q) ||
          pathNames.toLowerCase().contains(q) ||
          compatCatNames.toLowerCase().contains(q) ||
          compatTagText.contains(q);
    }).toList();

    if (matchedFolders.isEmpty && matchedProducts.isEmpty) {
      return const EmptyState(
        icon: Icons.search_off,
        title: 'Ничего не найдено',
        subtitle: 'Поиск идёт по всему каталогу: папкам, моделям и изделиям.',
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
      children: [
        if (matchedFolders.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 8, 4, 4),
            child: Text(
              'ПАПКИ',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
            ),
          ),
          ...matchedFolders.map(
            (c) => _folderTile(
              store,
              c,
              onLongPress: () => _showFolderCardMenu(store, c),
            ),
          ),
        ],
        if (matchedProducts.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 12, 4, 4),
            child: Text(
              'ИЗДЕЛИЯ',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
            ),
          ),
          ...matchedProducts.map(
            (p) => store.settings.catalogViewMode == 1
                ? _ProductRow(
                    product: p,
                    store: store,
                    onTap: () => _openDetail(p),
                    onLongPress: () => _showProductCardMenu(store, p),
                  )
                : _ProductCard(
                    product: p,
                    shortages: findShortages(p, store).length,
                    onTap: () => _openDetail(p),
                    onEdit: () => _openEditor(store, p),
                    onLongPress: () => _showProductCardMenu(store, p),
                  ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final viewMode = context.watch<AppStore>().settings.catalogViewMode;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Каталог изделий'),
        actions: [
          IconButton(
            tooltip: viewMode == 1 ? 'Режим плитки' : 'Режим списка',
            icon: Icon(viewMode == 1 ? Icons.grid_view : Icons.view_list),
            onPressed: () async {
              final store = context.read<AppStore>();
              await store.updateSettings(
                store.settings.copyWith(catalogViewMode: viewMode == 1 ? 0 : 1),
              );
            },
          ),
        ],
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

          if (_searching) {
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: _searchField(),
                ),
                Expanded(child: _searchResults(store)),
              ],
            );
          }

          final folders = store.productSubcategories(_currentCategoryId);
          final productsAtLevel = _currentCategoryId == null
              ? store.products.where((p) => p.categoryId == null).toList()
              : store.productsInCategoryList(_currentCategoryId!);
          final materialsAtLevel = _currentCategoryId == null
              ? const <MaterialItem>[]
              : store.materialsInCategoryList(_currentCategoryId!);
          final current = _current(store);

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: _searchField(),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                child: _breadcrumbs(store),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _addFolderHere(store),
                        icon: const Icon(Icons.create_new_folder_outlined),
                        label: Text(
                          current == null
                              ? 'Добавить папку'
                              : 'Добавить подпапку',
                        ),
                        style: catalogActionButtonStyle(context),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _addProductInFolder,
                        icon: const Icon(Icons.add_circle_outline),
                        label: const Text('Добавить изделие'),
                        style: catalogActionButtonStyle(context),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: KeyedSubtree(
                  key: ValueKey(_currentCategoryId ?? '__root__'),
                  child: folders.isEmpty &&
                      productsAtLevel.isEmpty &&
                      materialsAtLevel.isEmpty
                      ? EmptyState(
                          icon: Icons.folder_open_outlined,
                          title: current == null
                              ? 'Каталог пуст'
                              : 'Папка пуста',
                          subtitle: current == null
                              ? 'Создайте первую папку (например, марку автомобиля) или добавьте изделие.'
                              : 'Добавьте подпапку или изделие в этот раздел.',
                          actionLabel: current == null
                              ? 'Добавить папку'
                              : 'Добавить подпапку',
                          onAction: () => _addFolderHere(store),
                        )
                      : CustomScrollView(
                          slivers: [
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                              sliver: SliverReorderableList(
                                itemCount: folders.length,
                                onReorder: (oldIndex, newIndex) {
                                  store.reorderProductCategories(
                                    _currentCategoryId,
                                    oldIndex,
                                    newIndex,
                                  );
                                },
                                itemBuilder: (context, index) {
                                  final c = folders[index];
                                  return Padding(
                                    key: ValueKey('folder_${c.id}'),
                                    padding: EdgeInsets.zero,
                                    child: _folderTile(
                                      store,
                                      c,
                                      showDragHandle: true,
                                      dragIndex: index,
                                      onLongPress: () =>
                                          _showFolderCardMenu(store, c),
                                    ),
                                  );
                                },
                              ),
                            ),
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
                              sliver: SliverList(
                                delegate: SliverChildBuilderDelegate((
                                  context,
                                  index,
                                ) {
                                  if (index >= productsAtLevel.length) {
                                    final m = materialsAtLevel[
                                        index - productsAtLevel.length];
                                    return _LinkedMaterialCard(
                                      material: m,
                                      onTap: () =>
                                          _showMaterialCardMenu(store, m),
                                      onLongPress: () =>
                                          _showMaterialCardMenu(store, m),
                                    );
                                  }
                                  final p = productsAtLevel[index];
                                  return store.settings.catalogViewMode == 1
                                      ? _ProductRow(
                                          product: p,
                                          store: store,
                                          onTap: () => _openDetail(p),
                                          onLongPress: () =>
                                              _showProductCardMenu(store, p),
                                        )
                                      : _ProductCard(
                                          product: p,
                                          shortages: findShortages(
                                            p,
                                            store,
                                          ).length,
                                          onTap: () => _openDetail(p),
                                          onEdit: () => _openEditor(store, p),
                                          onLongPress: () =>
                                              _showProductCardMenu(store, p),
                                        );
                                },
                                childCount: productsAtLevel.length +
                                    materialsAtLevel.length),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _searchField() {
    return TextField(
      controller: _search,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: 'Поиск по названию или артикулу...',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: _searching
            ? IconButton(
                icon: const Icon(Icons.close),
                onPressed: () {
                  _search.clear();
                  setState(() {});
                },
              )
            : null,
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  final Product product;
  final int shortages;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback? onLongPress;

  const _ProductCard({
    required this.product,
    required this.shortages,
    required this.onTap,
    required this.onEdit,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final profitColor = product.profit >= 0
        ? Colors.greenAccent
        : Colors.redAccent;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 72,
                  height: 72,
                  child: product.photos.isEmpty
                      ? Container(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest,
                          child: const Icon(
                            Icons.directions_car_outlined,
                            color: Colors.white38,
                            size: 32,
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
                    if (product.article.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4, bottom: 2),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Арт. ${product.article}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ),
                      ),
                    if (product.description.isNotEmpty)
                      Text(
                        product.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface
                              .withValues(alpha: 0.6),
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
                        const Icon(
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

Color _darkenColor(Color c, double factor) {
  return Color.fromARGB(
    c.a.toInt(),
    (c.r * factor).round().clamp(0, 255),
    (c.g * factor).round().clamp(0, 255),
    (c.b * factor).round().clamp(0, 255),
  );
}

/// Компактная строка товара для режима «Список»:
/// иконка автомобильной марки (папки), название, артикул и цена.
class _ProductRow extends StatelessWidget {
  final Product product;
  final AppStore store;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _ProductRow({
    required this.product,
    required this.store,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final folder = product.categoryId == null
        ? null
        : store.productCategoryById(product.categoryId!);
    final profitColor = product.profit >= 0
        ? Colors.greenAccent
        : Colors.redAccent;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              FolderIcon(
                iconKey: folder?.icon ?? 'car',
                colorValue: folder?.colorValue,
                settings: store.settings,
                size: 40,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      [
                        if (product.article.isNotEmpty)
                          'Арт. ${product.article}',
                        'Себест. ${money(product.cost)}',
                      ].join(' • '),
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurface.withValues(alpha: 0.6),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    money(product.effectiveRegularPrice),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    'Прибыль ${money(product.profit)}',
                    style: TextStyle(fontSize: 11, color: profitColor),
                  ),
                ],
              ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right, size: 20, color: Colors.white38),
            ],
          ),
        ),
      ),
    );
  }
}

/// Карточка материала со склада, привязанного к папке каталога
/// (ссылка на существующую запись, без дубликата).
class _LinkedMaterialCard extends StatelessWidget {
  final MaterialItem material;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _LinkedMaterialCard({
    required this.material,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 72,
                  height: 72,
                  child: material.photos.isEmpty
                      ? Container(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest,
                          child: const Icon(
                            Icons.inventory_2_outlined,
                            color: Colors.white38,
                            size: 32,
                          ),
                        )
                      : StoredImage(
                          fileName: material.photos.first,
                          folder: PhotoService.materialPhotosDirName,
                        ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      material.name,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Остаток: ${fmt(material.stock)} ${material.unit}',
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.7),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Материал со склада',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.link, size: 18, color: Colors.white38),
            ],
          ),
        ),
      ),
    );
  }
}
