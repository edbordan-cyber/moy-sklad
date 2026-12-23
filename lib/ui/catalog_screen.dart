import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../models/app_settings.dart';
import '../models/product.dart';
import '../models/product_category.dart';
import '../services/photo_service.dart';
import '../theme.dart';
import '../utils.dart';
import 'catalog_stock_picker_dialog.dart';
import 'folder_icon.dart';
import 'photo_carousel.dart';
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

/// Декорация плиток каталога по настройкам пользователя (Настройки →
/// Редактор тем → «Плитки папок и карточек»). При дефолтных настройках
/// совпадает с прежним видом карточек.
BoxDecoration catalogTileDecoration(
  BuildContext context, {
  required Color baseColor,
  required Color borderColor,
  double borderWidth = 1,
  BorderRadius borderRadius = const BorderRadius.all(Radius.circular(16)),
}) {
  return AppTheme.tileDecoration(
    settings: context.read<AppStore>().settings,
    scheme: Theme.of(context).colorScheme,
    baseColor: baseColor,
    fallbackBorderColor: borderColor,
    borderWidth: borderWidth,
    borderRadius: borderRadius,
  );
}

/// Встроенные PNG марок (assets/images/brands/, 16 штук, нарезаны из
/// коллажа 4x4). Ключ — нормализованное имя марки: lower-case без
/// пробелов/пунктуации, поэтому «Dodge Challenger» и «MINI» находятся
/// одинаково надёжно. Карта общая для обычного каталога и селектора.
const Map<String, String> kCatalogBrandAssetByKey = {
  'volkswagen': 'assets/images/brands/1_vw.png',
  'audi': 'assets/images/brands/2_audi.png',
  'skoda': 'assets/images/brands/3_skoda.png',
  'seat': 'assets/images/brands/4_seat.png',
  'porsche': 'assets/images/brands/5_porsche.png',
  'bmw': 'assets/images/brands/6_bmw.png',
  'mini': 'assets/images/brands/7_mini.png',
  'mercedes': 'assets/images/brands/8_mercedes.png',
  'renault': 'assets/images/brands/9_renault.png',
  'peugeot': 'assets/images/brands/10_peugeot.png',
  'hyundai': 'assets/images/brands/11_hyundai.png',
  'kia': 'assets/images/brands/12_kia.png',
  'tank': 'assets/images/brands/13_tank.png',
  'geely': 'assets/images/brands/14_geely.png',
  'lexus': 'assets/images/brands/15_lexus.png',
  'dodgechallenger': 'assets/images/brands/16_dodge.png',
  'dodge': 'assets/images/brands/16_dodge.png',
};

String catalogBrandKey(String name) {
  return name.toLowerCase().replaceAll(RegExp(r'[^0-9a-zа-я]'), '');
}

/// Путь встроенного PNG марки по имени папки, либо null, если марки нет
/// в наборе из 16 иконок.
String? catalogBrandAssetForName(String name) =>
    kCatalogBrandAssetByKey[catalogBrandKey(name)];

/// Asset-путь встроенной обложки папки, сохранённой в поле `photo`
/// редактора папок ('brands/N_*.png' или полный 'assets/images/...').
/// Обычное фото из галереи/камеры (голое имя файла) возвращает null —
/// его показывает StoredImage из папки category_photos.
String? catalogCategoryPhotoAsset(String? photo) {
  if (photo == null || photo.isEmpty) return null;
  if (photo.startsWith('assets/images/')) return photo;
  if (photo.startsWith('brands/')) return 'assets/images/$photo';
  return null;
}

/// Диалог выбора родительской папки. Возвращает id выбранной папки,
/// пустую строку '' — явный выбор «В корень каталога», null — отмена
/// (закрытие диалога). Раньше отмена (null) не отличалась от выбора
/// корня, и папка/изделие ошибочно «переезжали» в корень при отмене.
Future<String?> showCatalogParentPicker(
  BuildContext context, {
  required String title,
  required List<ProductCategory> available,
}) {
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => SimpleDialog(
      title: Text(title),
      children: [
        ListTile(
          leading: const Icon(Icons.folder_outlined),
          title: const Text('В корень каталога'),
          onTap: () => Navigator.pop(dialogContext, ''),
        ),
        ...available.map(
          (c) => ListTile(
            leading: FolderIcon(
              iconKey: c.icon,
              colorValue: c.colorValue,
              settings: dialogContext.read<AppStore>().settings,
              size: 20,
            ),
            title: Text(c.name),
            onTap: () => Navigator.pop(dialogContext, c.id),
          ),
        ),
      ],
    ),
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

  /// Ключ состояния селектора «Подбор изделия»: системная кнопка «Назад»
  /// сначала должна пошагово откатить выбор в селекторе (изделие →
  /// двигатель → модель → марка), а не выбрасывать из каталога.
  final _selectorKey = GlobalKey<_SelectorScreenState>();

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
    // В режиме «Подбор изделия» назад ведёт состояние селектора:
    // поиск → изделие → двигатель → модель → марка → обычный каталог.
    if (context.read<AppStore>().settings.catalogViewMode == 2) {
      return _selectorKey.currentState?.handleBack() ?? false;
    }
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

  Future<void> _goUp(AppStore store) async {
    final current = _current(store);
    final parentId = current?.parentId;
    setState(() => _currentCategoryId = parentId);
  }

  Future<void> _openDetail(Product product) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProductDetailScreen(productId: product.id),
      ),
    );
    if (mounted) await context.read<AppStore>().reload();
  }

  Future<void> _openEditor(
    AppStore store,
    Product? product, {
    String? initialCategoryId,
  }) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => ProductEditorScreen(
          product: product,
          initialCategoryId: initialCategoryId ?? _currentCategoryId,
        ),
      ),
    );
    if (saved == true && mounted) await store.reload();
  }

  Future<void> _addProductInFolder() async {
    final store = context.read<AppStore>();
    final folderId = _currentCategoryId;
    if (folderId == null) {
      await _openEditor(store, null);
      return;
    }
    await _addProductToFolderId(store, folderId);
  }

  /// Добавить изделие в произвольную папку: сначала подбор существующих
  /// позиций со склада (привязка без создания дублей), при выборе
  /// «создать вручную» — редактор нового изделия сразу в этой папке.
  Future<void> _addProductToFolderId(AppStore store, String folderId) async {
    final result = await showCatalogStockPicker(
      context: context,
      categoryId: folderId,
    );
    if (result == null || !mounted) return;
    if (result.createManually) {
      await _openEditor(store, null, initialCategoryId: folderId);
      return;
    }
    if (result.productIds.isEmpty && result.materialIds.isEmpty) return;
    await store.linkProductsToCategory(result.productIds, folderId);
    await store.linkMaterialsToCategory(result.materialIds, folderId);
  }

  Future<void> _addFolderHere(AppStore store) async {
    await showProductCategoryForm(context, store, parentId: _currentCategoryId);
  }

  Future<void> _deleteFolder(AppStore store, ProductCategory cat) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Удалить папку?'),
        content: Text(
          'Папка «${cat.name}» и все её подпапки будут удалены. '
          'Изделия останутся, но станут «без папки».',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    // Если открыта сама папка или любая её вложенная папка — после
    // удаления вернуться в корень, иначе экран останется на «фантомной»
    // папке, которой уже нет в БД.
    final insideDeleted =
        _currentCategoryId != null &&
        (_currentCategoryId == cat.id ||
            store
                .productCategoryDescendantIds(cat.id)
                .contains(_currentCategoryId));
    await store.deleteProductCategory(cat.id);
    if (insideDeleted && mounted) {
      setState(() => _currentCategoryId = null);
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
                Icons.edit_outlined,
                color: Colors.lightBlueAccent,
              ),
              title: const Text('Редактировать'),
              onTap: () => Navigator.pop(dialogContext, 'edit'),
            ),
            ListTile(
              leading: const Icon(
                Icons.create_new_folder_outlined,
                color: Colors.greenAccent,
              ),
              title: const Text('Добавить подпапку'),
              onTap: () => Navigator.pop(dialogContext, 'addSub'),
            ),
            ListTile(
              leading: const Icon(
                Icons.add_circle_outline,
                color: Colors.greenAccent,
              ),
              title: const Text('Добавить изделие'),
              onTap: () => Navigator.pop(dialogContext, 'addProduct'),
            ),
            ListTile(
              leading: const Icon(
                Icons.arrow_upward,
                color: Colors.greenAccent,
              ),
              title: const Text('Выше'),
              onTap: () => Navigator.pop(dialogContext, 'up'),
            ),
            ListTile(
              leading: const Icon(
                Icons.arrow_downward,
                color: Colors.greenAccent,
              ),
              title: const Text('Ниже'),
              onTap: () => Navigator.pop(dialogContext, 'down'),
            ),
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
    if (action == 'edit') {
      await showProductCategoryForm(context, store, category: cat);
    } else if (action == 'addSub') {
      await showProductCategoryForm(context, store, parentId: cat.id);
    } else if (action == 'addProduct') {
      await _addProductToFolderId(store, cat.id);
    } else if (action == 'up') {
      await store.moveProductCategory(cat.id, -1);
    } else if (action == 'down') {
      await store.moveProductCategory(cat.id, 1);
    } else if (action == 'move') {
      await _moveCategoryToFolder(store, cat);
    } else if (action == 'delete') {
      await _deleteFolder(store, cat);
    }
  }

  Future<void> _moveCategoryToFolder(
    AppStore store,
    ProductCategory cat,
  ) async {
    final available = store.productCategories
        .where(
          (c) =>
              c.id != cat.id &&
              !store.productCategoryDescendantIds(cat.id).contains(c.id),
        )
        .toList();
    if (!mounted) return;
    // '' — явный выбор корня, null — отмена диалога (ничего не делать).
    // Раньше условие `newParent == null && !mounted` пропускало отмену,
    // и папка при отмене ошибочно перемещалась в корень.
    final picked = await showCatalogParentPicker(
      context,
      title: 'Куда переместить?',
      available: available,
    );
    if (picked == null || !mounted) return;
    await store.moveProductCategoryToParent(
      cat.id,
      picked.isEmpty ? null : picked,
    );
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
                Icons.open_in_new_rounded,
                color: Colors.lightBlueAccent,
              ),
              title: const Text('Открыть карточку'),
              onTap: () => Navigator.pop(dialogContext, 'open'),
            ),
            ListTile(
              leading: const Icon(
                Icons.edit_outlined,
                color: Colors.lightBlueAccent,
              ),
              title: const Text('Редактировать'),
              onTap: () => Navigator.pop(dialogContext, 'edit'),
            ),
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
    if (action == 'open') {
      await _openDetail(product);
    } else if (action == 'edit') {
      await _openEditor(store, product);
    } else if (action == 'move') {
      await _moveProductToFolder(store, product);
    } else if (action == 'delete') {
      await _deleteProductFromCatalog(store, product);
    }
  }

  Future<void> _moveProductToFolder(AppStore store, Product product) async {
    final available = store.productCategories.toList();
    if (!mounted) return;
    // '' — явный выбор корня, null — отмена диалога (ничего не делать).
    // Раньше отмена не отличалась от корня, и изделие при отмене
    // ошибочно «переезжало» без папки.
    final picked = await showCatalogParentPicker(
      context,
      title: 'Куда переместить изделие?',
      available: available,
    );
    if (picked == null || !mounted) return;
    final targetId = picked.isEmpty ? null : picked;
    final isPrimary = product.categoryId == targetId;
    final newCategoryId = isPrimary ? null : product.categoryId;
    final newCompatIds = product.compatibleCategoryIds
        .where((id) => id != targetId)
        .toList();
    await store.saveProduct(
      product.copyWith(
        categoryId: newCategoryId,
        clearCategory: isPrimary,
        compatibleCategoryIds: [
          ...newCompatIds,
          if (targetId != null) targetId,
        ],
      ),
    );
  }

  Future<void> _deleteProductFromCatalog(
    AppStore store,
    Product product,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Удалить изделие?'),
        content: Text('Изделие «${product.name}» будет удалено безвозвратно.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    await store.deleteProduct(product);
  }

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

  Widget _folderIcon(BuildContext context, ProductCategory cat) {
    return FolderIcon(
      iconKey: cat.icon,
      colorValue: cat.colorValue,
      settings: context.read<AppStore>().settings,
      size: 20,
    );
  }

  @override
  Widget build(BuildContext context) {
    final viewMode = context.watch<AppStore>().settings.catalogViewMode;
    final isCatalogTabActive = context.watch<AppStore>().settings.catalogViewMode == 2;

    // Mode 2: Selector mode (full screen, different layout)
    // Показываем selector всегда, когда активна вкладка «Каталог» (устанавливается из AppShell)
    if (isCatalogTabActive) {
      return _SelectorScreen(
        key: _selectorKey,
        store: context.read<AppStore>(),
        onBackToCatalog: () {
          final store = context.read<AppStore>();
          store.updateSettings(store.settings.copyWith(catalogViewMode: 0));
        },
      );
    }

    // Обычный режим каталога (viewMode 0 или 1) — возвращаем старый экран
    // для совместимости, но с ограниченным функционалом
    final store = context.read<AppStore>();
    final currentView = store.settings.catalogViewMode;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Каталог'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.tune),
            tooltip: 'Вид каталога',
            onPressed: () async {
              final store = context.read<AppStore>();
              final current = store.settings.catalogViewMode;
              final next = (current + 1) % 3;
              await store.updateSettings(
                store.settings.copyWith(catalogViewMode: next),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.view_module),
            tooltip: 'Подбор изделия',
            onPressed: () async {
              await store.updateSettings(
                store.settings.copyWith(catalogViewMode: 2),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          _buildSearchAndFilterBar(context),
          Expanded(
            child: _currentCategoryId == null
                ? _buildRootView(context)
                : _buildFolderView(context),
          ),
        ],
      ),
      floatingActionButton: _buildFab(context),
    );
  }

  Widget _buildSearchAndFilterBar(BuildContext context) {
    final store = context.read<AppStore>();
    final scheme = Theme.of(context).colorScheme;
    final displayMode = store.settings.catalogDisplayMode;
    final isSelector = store.settings.catalogViewMode == 2;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        children: [
          TextField(
            controller: _search,
            decoration: InputDecoration(
              hintText: 'Поиск по названию или артикулу...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searching
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _search.clear();
                        setState(() {});
                      },
                    )
                  : null,
              filled: true,
              fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          _buildFilterChips(store),
          if (!isSelector) ...[
            const SizedBox(height: 8),
            // Режим отображения каталога
            DropdownButton<int>(
              value: displayMode,
              icon: const Icon(Icons.view_list),
              elevation: 16,
              style: const TextStyle(color: Colors.deepPurple),
              underline: Container(
                height: 2,
                color: Colors.deepPurpleAccent,
              ),
              onChanged: (int? newMode) {
                store.updateSettings(store.settings.copyWith(catalogDisplayMode: newMode!));
              },
              items: <DropdownMenuItem<int>>[
                const DropdownMenuItem<int>(
                  value: 0,
                  child: Text('Плитка'),
                ),
                const DropdownMenuItem<int>(
                  value: 1,
                  child: Text('Компакт'),
                ),
                const DropdownMenuItem<int>(
                  value: 2,
                  child: Text('Список'),
                ),
                const DropdownMenuItem<int>(
                  value: 3,
                  child: Text('Полный текст'),
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 8),
            // В режиме селектора показываем кнопки добавления
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _addFolderHere(store),
                    icon: const Icon(Icons.create_new_folder_outlined),
                    label: const Text('+ Добавить папку'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: scheme.primary,
                      side: BorderSide(color: scheme.primary.withValues(alpha: 0.5)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                      textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _addProductInFolder,
                    icon: const Icon(Icons.add_circle_outline),
                    label: const Text('+ Добавить изделие'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: scheme.primary,
                      side: BorderSide(color: scheme.primary.withValues(alpha: 0.5)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                      textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFilterChips(AppStore store) {
    final scheme = Theme.of(context).colorScheme;
    final filter = store.settings.catalogFilter;
    final sort = store.settings.catalogSort;
    final compact = store.settings.catalogCompactView;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          // Filter chips
          _FilterChip(
            label: 'Все',
            selected: filter == 0,
            onTap: () =>
                store.updateSettings(store.settings.copyWith(catalogFilter: 0)),
          ),
          const SizedBox(width: 8),
          _FilterChip(
            label: 'В наличии',
            selected: filter == 1,
            onTap: () =>
                store.updateSettings(store.settings.copyWith(catalogFilter: 1)),
          ),
          const SizedBox(width: 8),
          _FilterChip(
            label: 'Ниже порога',
            selected: filter == 2,
            onTap: () =>
                store.updateSettings(store.settings.copyWith(catalogFilter: 2)),
          ),
          const SizedBox(width: 16),
          // Sort dropdown
          _SortDropdown(
            value: sort,
            onChanged: (v) =>
                store.updateSettings(store.settings.copyWith(catalogSort: v)),
          ),
          const SizedBox(width: 16),
          // Compact view toggle
          _CompactToggle(
            isCompact: compact,
            onChanged: (v) => store.updateSettings(
              store.settings.copyWith(catalogCompactView: v),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRootView(BuildContext context) {
    final store = context.watch<AppStore>();
    final scheme = Theme.of(context).colorScheme;
    final allCategories = store.rootProductCategories;
    final allProducts =
        store.rootProducts.where((p) => _matchesFilter(p, store)).toList()
          ..sort((a, b) => _sortComparator(store, a, b));
    // Поиск раньше ни на что не влиял (список его игнорировал).
    final categories = _searching
        ? allCategories
              .where((c) => c.name.toLowerCase().contains(_query))
              .toList()
        : allCategories;
    final products = _searching
        ? allProducts.where((p) => _matchesSearch(p)).toList()
        : allProducts;

    if (allCategories.isEmpty && allProducts.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.inventory_2_outlined,
              size: 64,
              color: scheme.onSurface.withValues(alpha: 0.3),
            ),
            const SizedBox(height: 16),
            Text(
              'Каталог пуст',
              style: TextStyle(
                fontSize: 18,
                color: scheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Добавьте папки или изделия через меню «+»',
              style: TextStyle(
                fontSize: 14,
                color: scheme.onSurface.withValues(alpha: 0.4),
              ),
            ),
          ],
        ),
      );
    }

    // Если нет папок (категорий), но есть изделия — сразу показываем изделия
    if (allCategories.isEmpty && !allProducts.isEmpty) {
      return _productsOnlyView(context, allProducts, scheme, isRoot: true);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 100),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _addFolderHere(store),
                  icon: const Icon(Icons.create_new_folder_outlined),
                  label: const Text('Добавить папку'),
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
        if (categories.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Text(
              'ПАПКИ',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface.withValues(alpha: 0.5),
              ),
            ),
          ),
          ...categories.map(
            (c) => _FolderCard(
              category: c,
              onTap: () => setState(() => _currentCategoryId = c.id),
              onLongPress: () => _showFolderCardMenu(store, c),
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (products.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Text(
              'ИЗДЕЛИЯ БЕЗ ПАПКИ',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface.withValues(alpha: 0.5),
              ),
            ),
          ),
          ...products.map(
            (p) => store.settings.catalogCompactView
                ? _ProductCompactCard(
                    product: p,
                    shortages: findShortages(p, store).length,
                    onTap: () => _openDetail(p),
                    onEdit: () => _openEditor(store, p),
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
        if (_searching && products.isEmpty && categories.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Ничего не найдено по запросу «$_query»',
              style: TextStyle(
                fontSize: 14,
                color: scheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ),
        if (products.isEmpty && categories.isEmpty) const SizedBox(height: 100),
      ],
    );
  }

  Widget _buildFolderView(BuildContext context) {
    final store = context.watch<AppStore>();
    final scheme = Theme.of(context).colorScheme;
    final current = _current(store);
    final allSubCategories = store.productSubcategories(_currentCategoryId!);
    final subCategories = _searching
        ? allSubCategories
              .where((c) => c.name.toLowerCase().contains(_query))
              .toList()
        : allSubCategories;
    final allProducts =
        store
            .productsInCategoryList(_currentCategoryId!)
            .where((p) => _matchesFilter(p, store))
            .toList()
          ..sort((a, b) => _sortComparator(store, a, b));
    final products = _searching
        ? allProducts.where((p) => _matchesSearch(p)).toList()
        : allProducts;

    return Column(
      children: [
        // Breadcrumbs
        _buildBreadcrumbs(store),
        // Content
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 100),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _addFolderHere(store),
                        icon: const Icon(Icons.create_new_folder_outlined),
                        label: const Text('Добавить подпапку'),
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
              if (subCategories.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 8,
                  ),
                  child: Text(
                    'ПОДПАПКИ',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface.withValues(alpha: 0.5),
                    ),
                  ),
                ),
                ...subCategories.map(
                  (c) => _FolderCard(
                    category: c,
                    onTap: () => setState(() => _currentCategoryId = c.id),
                    onLongPress: () => _showFolderCardMenu(store, c),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              if (products.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 8,
                  ),
                  child: Text(
                    'ИЗДЕЛИЯ В ПАПКЕ',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface.withValues(alpha: 0.5),
                    ),
                  ),
                ),
                ...products.map(
                  (p) => store.settings.catalogCompactView
                      ? _ProductCompactCard(
                          product: p,
                          shortages: findShortages(p, store).length,
                          onTap: () => _openDetail(p),
                          onEdit: () => _openEditor(store, p),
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
              if (_searching && products.isEmpty && subCategories.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Ничего не найдено по запросу «$_query»',
                    style: TextStyle(
                      fontSize: 14,
                      color: scheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                ),
              if (!_searching && products.isEmpty && subCategories.isEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.folder_open,
                          size: 48,
                          color: scheme.onSurface.withValues(alpha: 0.3),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Папка пуста',
                          style: TextStyle(
                            fontSize: 16,
                            color: scheme.onSurface.withValues(alpha: 0.5),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Добавьте подпапки или изделия через меню «+»',
                          style: TextStyle(
                            fontSize: 13,
                            color: scheme.onSurface.withValues(alpha: 0.4),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBreadcrumbs(AppStore store) {
    final current = _current(store);
    if (current == null) return const SizedBox.shrink();

    final chain = <ProductCategory>[];
    ProductCategory? cursor = current;
    while (cursor != null) {
      chain.insert(0, cursor);
      cursor = cursor.parentId != null
          ? store.productCategoryById(cursor.parentId!)
          : null;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            GestureDetector(
              onTap: () => setState(() => _currentCategoryId = null),
              child: Row(
                children: [
                  Icon(
                    Icons.folder_outlined,
                    size: 16,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Каталог',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),
            ...chain.map(
              (c) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.chevron_right,
                      size: 16,
                      color: Theme.of(context).colorScheme.onSurface
                          .withValues(alpha: 0.5),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () => setState(() => _currentCategoryId = c.id),
                      child: Row(
                        children: [
                          _folderIcon(context, c),
                          const SizedBox(width: 6),
                          Text(
                            c.name,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: c.id == current.id
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: c.id == current.id
                                  ? Theme.of(context).colorScheme.onSurface
                                  : Theme.of(context).colorScheme.onSurface
                                        .withValues(alpha: 0.6),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFab(BuildContext context) {
    final store = context.read<AppStore>();
    final scheme = Theme.of(context).colorScheme;

    return FloatingActionButton.extended(
      onPressed: () => _addFolderHere(store),
      icon: const Icon(Icons.add),
      label: const Text('Добавить'),
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      elevation: 4,
    );
  }

  bool _matchesSearch(Product p) {
    if (!_searching) return true;
    return p.name.toLowerCase().contains(_query) ||
        p.article.toLowerCase().contains(_query);
  }

  bool _matchesFilter(Product p, AppStore store) {
    switch (store.settings.catalogFilter) {
      case 1:
        return p.stock > 0;
      case 2:
        return p.isLowFinished;
      default:
        return true;
    }
  }

  int _sortComparator(AppStore store, Product a, Product b) {
    switch (store.settings.catalogSort) {
      case 1:
        // В наличии → по артикулу
        final aHas = a.stock > 0 ? 0 : 1;
        final bHas = b.stock > 0 ? 0 : 1;
        if (aHas != bHas) return aHas.compareTo(bHas);
        return a.article.compareTo(b.article);
      case 2:
        // По артикулу
        return a.article.compareTo(b.article);
      case 3:
        // По названию
        return a.name.compareTo(b.name);
      default:
        // По умолчанию: в наличии → по артикулу
        final aHas = a.stock > 0 ? 0 : 1;
        final bHas = b.stock > 0 ? 0 : 1;
        if (aHas != bHas) return aHas.compareTo(bHas);
        return a.article.compareTo(b.article);
    }
  }
}

// ==================== Filter / Sort / Compact Widgets ====================

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: scheme.primary.withValues(alpha: 0.2),
      checkmarkColor: scheme.primary,
      labelStyle: TextStyle(
        color: selected ? scheme.primary : scheme.onSurface,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        fontSize: 13,
      ),
      side: BorderSide(
        color: selected
            ? scheme.primary
            : scheme.outline.withValues(alpha: 0.3),
      ),
      backgroundColor: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }
}

class _SortDropdown extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;

  const _SortDropdown({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PopupMenuButton<int>(
      onSelected: onChanged,
      initialValue: value,
      itemBuilder: (_) => const [
        PopupMenuItem(value: 0, child: Text('По умолчанию')),
        PopupMenuItem(value: 1, child: Text('В наличии → по артикулу')),
        PopupMenuItem(value: 2, child: Text('По артикулу')),
        PopupMenuItem(value: 3, child: Text('По названию')),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: scheme.outline.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.sort,
              size: 16,
              color: scheme.onSurface.withValues(alpha: 0.7),
            ),
            const SizedBox(width: 6),
            Text(
              _label(value),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.keyboard_arrow_down,
              size: 16,
              color: scheme.onSurface.withValues(alpha: 0.7),
            ),
          ],
        ),
      ),
    );
  }

  String _label(int v) {
    switch (v) {
      case 1:
        return 'В наличии → артикул';
      case 2:
        return 'Артикул';
      case 3:
        return 'Название';
      default:
        return 'По умолчанию';
    }
  }
}

class _CompactToggle extends StatelessWidget {
  final bool isCompact;
  final ValueChanged<bool> onChanged;

  const _CompactToggle({required this.isCompact, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: () => onChanged(!isCompact),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: scheme.outline.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              isCompact ? '−' : '+',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              isCompact ? 'Компактно' : 'Полный',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }
}

// ==================== Folder / Product Cards ====================

class _FolderCard extends StatelessWidget {
  final ProductCategory category;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _FolderCard({
    required this.category,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final store = context.read<AppStore>();
    final scheme = Theme.of(context).colorScheme;
    final displayMode = store.settings.catalogDisplayMode;
    final isCompact = displayMode == 1;

    final photo = category.photo;
    final hasPhoto = photo != null && photo.isNotEmpty;
    // Встроенная обложка марки из редактора ('brands/N_*.png') или,
    // если своего фото нет, PNG марки по имени папки (корневые папки).
    final photoAsset = catalogCategoryPhotoAsset(photo);
    final brandAsset = !hasPhoto
        ? catalogBrandAssetForName(category.name)
        : null;

    // Определяем размеры в зависимости от режима
    final double cardAspectRatio = isCompact ? 1.0 : 16 / 9;
    final double padding = isCompact ? 4.0 : 8.0;
    final double titleFontSize = isCompact ? 11.0 : 16.0;
    final double borderRadius = isCompact ? 10.0 : 16.0;
    final double borderWidth = isCompact ? 1.0 : 1.5;

    return GestureDetector(
      // opaque: тап срабатывает по всей карточке, включая градиентный
      // оверлей и прозрачные области Stack (раньше хит-тест мог теряться).
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 2, vertical: isCompact ? 3 : 6),
        decoration: catalogTileDecoration(
          context,
          baseColor: scheme.surfaceContainerHighest.withValues(alpha: isCompact ? 0.2 : 0.3),
          borderColor: scheme.outline.withValues(alpha: isCompact ? 0.2 : 0.2),
          borderWidth: borderWidth,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(borderRadius),
          child: Stack(
            children: [
              // Left container: photo / icon (no text)
              AspectRatio(
                aspectRatio: cardAspectRatio,
                child: hasPhoto && photoAsset != null
                    ? SizedBox.expand(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            // Semi-transparent gradient for text readability
                            Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.transparent,
                                    Colors.black.withValues(alpha: 0.6),
                                  ],
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(8),
                              child: Image.asset(
                                photoAsset,
                                fit: BoxFit.contain,
                                errorBuilder: (_, __, ___) => Container(),
                              ),
                            ),
                          ],
                        ),
                      )
                    : hasPhoto
                    ? StoredImage(
                        fileName: photo!,
                        folder: PhotoService.categoryPhotosDirName,
                        fit: BoxFit.cover,
                      )
                    : brandAsset != null
                    ? SizedBox.expand(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.transparent,
                                    Colors.black.withValues(alpha: 0.6),
                                  ],
                                ),
                              ),
                            ),
                            Padding(
                              padding: EdgeInsets.all(padding),
                              child: Image.asset(
                                brandAsset,
                                fit: BoxFit.contain,
                                errorBuilder: (_, __, ___) => Container(),
                              ),
                            ),
                          ],
                        ),
                      )
                    : Container(
                        // Empty state - just the tile background color
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest.withValues(alpha: isCompact ? 0.2 : 0.3),
                        ),
                      ),
              ),
              // Right side: title and status below
              // Title shows only in tile mode (not compact)
              if (!isCompact)
                Positioned(
                  left: 70,
                  right: 12,
                  top: 0,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Title row with edit button
                      Row(
                        children: [
                          // Title: 2-3 line wrap, large contrast
                          Expanded(
                            child: Text(
                              category.name,
                              style: TextStyle(
                                fontSize: titleFontSize,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurface,
                                height: 1.2,
                              ),
                              maxLines: isCompact ? 1 : 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          // Compact edit button (opens edit form, doesn't interfere with onTap)
                          if (!isCompact)
                            IconButton(
                              icon: const Icon(Icons.edit_outlined, size: 16, color: Colors.grey),
                              tooltip: 'Редактировать',
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                              onPressed: () => showProductCategoryForm(context, context.read<AppStore>(), category: category),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: isCompact ? 1 : 2),
                    // Status subtitle (empty by default, set by caller if needed)
                    const Text(''),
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

class _ProductCard extends StatelessWidget {
  final Product product;
  final int shortages;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onLongPress;

  const _ProductCard({
    required this.product,
    required this.shortages,
    required this.onTap,
    required this.onEdit,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isLow = product.isLowFinished;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        decoration: catalogTileDecoration(
          context,
          baseColor: isLow
              ? scheme.errorContainer.withValues(alpha: 0.15)
              : scheme.surfaceContainerHighest.withValues(alpha: 0.3),
          borderColor: isLow
              ? scheme.error.withValues(alpha: 0.7)
              : scheme.outline.withValues(alpha: 0.2),
          borderWidth: isLow ? 2 : 1,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Photo
            AspectRatio(
              aspectRatio: 16 / 10,
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(16),
                ),
                child: product.photos.isEmpty
                    ? Container(
                        color: scheme.surfaceContainerHighest.withValues(
                          alpha: 0.5,
                        ),
                        child: Center(
                          child: Icon(
                            Icons.inventory_2_outlined,
                            size: 40,
                            color: scheme.onSurface.withValues(alpha: 0.3),
                          ),
                        ),
                      )
                    : StoredImage(
                        fileName: product.photos.first,
                        fit: BoxFit.cover,
                      ),
              ),
            ),
            // Content
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          product.name,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: isLow ? scheme.error : scheme.onSurface,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (product.article.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primary.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            product.article,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        tooltip: 'Редактировать изделие',
                        color: scheme.primary,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: 36,
                        ),
                        onPressed: onEdit,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      // Stock
                      _StatChip(
                        icon: Icons.inventory_2,
                        label: fmt(product.stock),
                        color: product.stock > 0
                            ? Colors.greenAccent
                            : Colors.redAccent,
                        isLow: product.stock == 0,
                      ),
                      const SizedBox(width: 8),
                      // Price
                      _StatChip(
                        icon: Icons.attach_money,
                        label: money(product.effectiveRegularPrice),
                        color: Colors.greenAccent,
                      ),
                      const SizedBox(width: 8),
                      // Shortages
                      if (shortages > 0)
                        _StatChip(
                          icon: Icons.warning_amber_rounded,
                          label: '$shortages',
                          color: Colors.amber,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductCompactCard extends StatelessWidget {
  final Product product;
  final int shortages;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onLongPress;

  const _ProductCompactCard({
    required this.product,
    required this.shortages,
    required this.onTap,
    required this.onEdit,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isLow = product.isLowFinished;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: catalogTileDecoration(
          context,
          baseColor: isLow
              ? scheme.errorContainer.withValues(alpha: 0.15)
              : scheme.surfaceContainerHighest.withValues(alpha: 0.3),
          borderColor: isLow
              ? scheme.error.withValues(alpha: 0.7)
              : scheme.outline.withValues(alpha: 0.2),
          borderWidth: isLow ? 2 : 1,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            // Thumbnail
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: product.photos.isEmpty
                  ? Container(
                      width: 48,
                      height: 48,
                      color: scheme.surfaceContainerHighest.withValues(
                        alpha: 0.5,
                      ),
                      child: Center(
                        child: Icon(
                          Icons.inventory_2_outlined,
                          size: 22,
                          color: scheme.onSurface.withValues(alpha: 0.3),
                        ),
                      ),
                    )
                  : SizedBox(
                      width: 48,
                      height: 48,
                      child: StoredImage(
                        fileName: product.photos.first,
                        fit: BoxFit.cover,
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            // Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    product.name,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isLow ? scheme.error : scheme.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (product.article.isNotEmpty)
                    Text(
                      product.article,
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.edit_outlined, size: 18),
              tooltip: 'Редактировать изделие',
              color: scheme.primary,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              onPressed: onEdit,
            ),
            // Stats
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  money(product.effectiveRegularPrice),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.greenAccent,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      product.stock > 0 ? Icons.check_circle : Icons.cancel,
                      size: 12,
                      color: product.stock > 0
                          ? Colors.greenAccent
                          : Colors.redAccent,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      fmt(product.stock),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: product.stock > 0
                            ? Colors.greenAccent
                            : Colors.redAccent,
                      ),
                    ),
                    if (shortages > 0) ...[
                      const SizedBox(width: 6),
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 12,
                        color: Colors.amber,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        '$shortages',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.amber,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final bool isLow;

  const _StatChip({
    required this.icon,
    required this.label,
    required this.color,
    this.isLow = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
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
    );
  }
}

// ==================== SELECTOR SCREEN (NEW DESIGN) ====================

/// Цвета нового дизайна "Подбор изделия"
class _SelectorColors {
  static const bgStart = Color(0xFF061412);
  static const bgEnd = Color(0xFF0B221E);
  static const cardBg = Color(0xFF112824);
  static const cardBorder = Color(0xFF1E423C);
  static const accent = Color(0xFF1DE9B6);
  static const accentDark = Color(0xFF00E5B0);
  static const textPrimary = Color(0xFFFFFFFF);
  static const textSecondary = Color(0xFFB0D9CE);
  static const textMuted = Color(0xFF6A8A82);
  static const warning = Color(0xFFF59E0B);
  static const error = Color(0xFFEF4444);
}

class _SelectorScreen extends StatefulWidget {
  final AppStore store;
  final VoidCallback onBackToCatalog;

  const _SelectorScreen({Key? key, required this.store, required this.onBackToCatalog});

  @override
  State<_SelectorScreen> createState() => _SelectorScreenState();
}

class _SelectorScreenState extends State<_SelectorScreen>
    with TickerProviderStateMixin {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  String _searchQuery = '';

  // Секции шагов: после выбора запись автоматически прокручивается к
  // следующему шагу, иначе пользователь на верхнем экране не видел,
  // что нажатие сработало («перехода в подпапки нет»).
  final _brandSectionKey = GlobalKey();
  final _modelSectionKey = GlobalKey();
  final _engineSectionKey = GlobalKey();
  final _productsSectionKey = GlobalKey();
  final _productDetailKey = GlobalKey();

  // Цвета селектора берутся из настроек темы (текст, вторичный текст,
  // акцент), а не захардкожены: редактор тем применяется и здесь.
  ColorScheme get _scheme => Theme.of(context).colorScheme;
  AppSettings get _settings => widget.store.settings;
  Color get _selAccent => _settings.accentColor != null
      ? Color(_settings.accentColor!)
      : _scheme.primary;
  Color get _selText => _settings.textColor != null
      ? Color(_settings.textColor!)
      : _scheme.onSurface;
  Color get _selTextSecondary => _settings.textSecondaryColor != null
      ? Color(_settings.textSecondaryColor!)
      : _scheme.onSurfaceVariant;
  Color get _selTextMuted => _selTextSecondary.withValues(alpha: 0.72);
  Color get _selCardBase =>
      _scheme.surfaceContainerHighest.withValues(alpha: 0.3);
  Color get _selBorder => _scheme.outline.withValues(alpha: 0.25);

  void _scrollToSection(GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final sectionContext = key.currentContext;
      if (sectionContext == null || !mounted) return;
      Scrollable.ensureVisible(
        sectionContext,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
        alignment: 0.02,
      );
    });
  }

  // Selection state
  ProductCategory? _selectedBrand;
  ProductCategory? _selectedModel;
  ProductCategory? _selectedEngine;
  String? _engineNote;
  List<Product> _productsForEngine = [];
  Product? _selectedProduct;

  // Animation controllers
  late final AnimationController _brandAnimController;
  late final AnimationController _modelAnimController;
  late final AnimationController _engineAnimController;
  late final AnimationController _productAnimController;

  @override
  void initState() {
    super.initState();
    _brandAnimController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _modelAnimController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _engineAnimController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _productAnimController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    // Initially open brand step
    _brandAnimController.forward();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    _brandAnimController.dispose();
    _modelAnimController.dispose();
    _engineAnimController.dispose();
    _productAnimController.dispose();
    super.dispose();
  }

  List<ProductCategory> get _brands => widget.store.productSubcategories(null);

  List<ProductCategory> get _models => _selectedBrand != null
      ? widget.store.productSubcategories(_selectedBrand!.id)
      : [];

  List<ProductCategory> get _engines => _selectedModel != null
      ? widget.store.productSubcategories(_selectedModel!.id)
      : [];

  /// Изделия двигателя с учётом подпапок: изделие относится к двигателю,
  /// если его основная папка или папка совместимости находится внутри
  /// поддерева двигателя (а не только в самой папке двигателя).
  List<Product> _productsInEngine(ProductCategory engine) {
    final ids = widget.store.productCategoryDescendantIds(engine.id)
      ..add(engine.id);
    return widget.store.products
        .where(
          (p) =>
              (p.categoryId != null && ids.contains(p.categoryId)) ||
              p.compatibleCategoryIds.any(ids.contains),
        )
        .toList();
  }

  void _onBrandTap(ProductCategory brand) {
    HapticFeedback.lightImpact();
    setState(() {
      _selectedBrand = brand;
      _selectedModel = null;
      _selectedEngine = null;
      _engineNote = null;
      _productsForEngine = [];
      _selectedProduct = null;
    });
    _modelAnimController.forward(from: 0);
    _scrollToSection(_modelSectionKey);
  }

  void _onModelTap(ProductCategory model) {
    HapticFeedback.lightImpact();
    setState(() {
      _selectedModel = model;
      _selectedEngine = null;
      _engineNote = null;
      _productsForEngine = [];
      _selectedProduct = null;
    });
    _engineAnimController.forward(from: 0);
    _scrollToSection(_engineSectionKey);
  }

  void _onEngineTap(ProductCategory engine) {
    HapticFeedback.lightImpact();
    final products = _productsInEngine(engine);

    String? note;
    if (engine.name.contains('⚠')) {
      note = engine.name.split('⚠').last.trim();
    }

    setState(() {
      _selectedEngine = engine;
      _engineNote = note;
      _productsForEngine = products;
      _selectedProduct = products.isNotEmpty ? products.first : null;
    });
    _productAnimController.forward(from: 0);
    _scrollToSection(_productsSectionKey);
  }

  void _onProductTap(Product product) {
    HapticFeedback.lightImpact();
    setState(() => _selectedProduct = product);
    _scrollToSection(_productDetailKey);
  }

  void _clearSelection() {
    HapticFeedback.mediumImpact();
    setState(() {
      _selectedBrand = null;
      _selectedModel = null;
      _selectedEngine = null;
      _engineNote = null;
      _productsForEngine = [];
      _selectedProduct = null;
      _searchQuery = '';
      _searchController.clear();
    });
    _brandAnimController.forward(from: 0);
    _modelAnimController.reset();
    _engineAnimController.reset();
    _productAnimController.reset();
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    }
  }

  /// Навигация назад по уровням внутри селектора. Возвращает false,
  /// если выбор уже на уровне марок — тогда вызывающий выходит из
  /// селектора в обычный каталог.
  bool _goBackSelection() {
    if (_selectedProduct != null) {
      setState(() => _selectedProduct = null);
      _scrollToSection(_productsSectionKey);
      return true;
    }
    if (_selectedEngine != null) {
      setState(() {
        _selectedEngine = null;
        _engineNote = null;
        _productsForEngine = [];
      });
      _productAnimController.reset();
      _scrollToSection(_engineSectionKey);
      return true;
    }
    if (_selectedModel != null) {
      setState(() => _selectedModel = null);
      _engineAnimController.reset();
      _scrollToSection(_modelSectionKey);
      return true;
    }
    if (_selectedBrand != null) {
      setState(() => _selectedBrand = null);
      _modelAnimController.reset();
      _scrollToSection(_brandSectionKey);
      return true;
    }
    return false;
  }

  /// Системная кнопка «Назад» в селекторе (вызывается из
  /// CatalogScreenState.handleBack через AppShell).
  bool handleBack() {
    if (_searchQuery.isNotEmpty) {
      _searchController.clear();
      setState(() => _searchQuery = '');
      return true;
    }
    return _goBackSelection();
  }

  /// Перечитать выбранные объекты из стора после правок/удалений через
  /// меню: старые снапшоты в _selected* иначе показывают прежние
  /// название/фото и держат удалённые папки.
  void _syncSelectionFromStore() {
    if (!mounted) return;
    setState(() {
      _selectedBrand = _selectedBrand == null
          ? null
          : widget.store.productCategoryById(_selectedBrand!.id);
      if (_selectedBrand == null) {
        _selectedModel = null;
        _selectedEngine = null;
        _engineNote = null;
        _productsForEngine = [];
        _selectedProduct = null;
        return;
      }
      _selectedModel = _selectedModel == null
          ? null
          : widget.store.productCategoryById(_selectedModel!.id);
      if (_selectedModel == null ||
          _selectedModel!.parentId != _selectedBrand!.id) {
        _selectedModel = null;
        _selectedEngine = null;
        _engineNote = null;
        _productsForEngine = [];
        _selectedProduct = null;
        return;
      }
      _selectedEngine = _selectedEngine == null
          ? null
          : widget.store.productCategoryById(_selectedEngine!.id);
      if (_selectedEngine == null ||
          _selectedEngine!.parentId != _selectedModel!.id) {
        _selectedEngine = null;
        _engineNote = null;
        _productsForEngine = [];
        _selectedProduct = null;
        return;
      }
      _productsForEngine = _productsInEngine(_selectedEngine!);
      _selectedProduct = _selectedProduct == null
          ? null
          : widget.store.productById(_selectedProduct!.id);
    });
  }

  /// Добавить папку на текущем уровне селектора (parentId null — марка).
  Future<void> _addFolder(String? parentId) async {
    await showProductCategoryForm(context, widget.store, parentId: parentId);
    _syncSelectionFromStore();
  }

  /// Добавить изделие в папку селектора: подбор со склада или ручное
  /// создание через редактор (как в обычном каталоге).
  Future<void> _addProductToCategory(String categoryId) async {
    final store = widget.store;
    final result = await showCatalogStockPicker(
      context: context,
      categoryId: categoryId,
    );
    if (result == null || !mounted) return;
    if (result.createManually) {
      final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute<bool>(
          builder: (_) => ProductEditorScreen(initialCategoryId: categoryId),
        ),
      );
      if (saved == true && mounted) await store.reload();
      _syncSelectionFromStore();
      return;
    }
    if (result.productIds.isEmpty && result.materialIds.isEmpty) return;
    await store.linkProductsToCategory(result.productIds, categoryId);
    await store.linkMaterialsToCategory(result.materialIds, categoryId);
    _syncSelectionFromStore();
  }

  // Нарезанные из коллажа 4x4 прозрачные PNG машин (assets/images/brands/)
  // лежат в общей карте kCatalogBrandAssetByKey вверху файла — ей же
  // пользуется обычный каталог для обложек корневых папок.
  String _brandKey(String name) => catalogBrandKey(name);

  String _brandSlug(String name) {
    final s = name.toLowerCase().replaceAll('ё', 'е');
    return s
        .replaceAll(RegExp(r'[^0-9a-zа-я]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .trim();
  }

  String _modelSlug(String name) {
    final s = name.toLowerCase().replaceAll('ё', 'е');
    return s
        .replaceAll(RegExp(r'[^0-9a-zа-я]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .trim()
        .replaceAll('_', '');
  }

  String _getBrandAssetPath(String brandName) {
    final mapped = kCatalogBrandAssetByKey[_brandKey(brandName)];
    if (mapped != null) return mapped;
    final slug = _brandSlug(brandName);
    return 'assets/brands/$slug.png';
  }

  String _getModelAssetPath(String modelName) {
    final slug = _modelSlug(modelName);
    return 'assets/models/$slug.webp';
  }

  // Long-press меню папки в селекторе (марка, модель и двигатель):
  // редактировать / добавить подпапку / добавить изделие / выше / ниже /
  // переместить / удалить. Раньше меню было только у марки, а плитки
  // моделей и двигателей без детей/изделий вообще не реагировали на тап.
  Future<void> _showSelectorFolderMenu(ProductCategory brand) async {
    HapticFeedback.mediumImpact();
    final store = widget.store;
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('«${brand.name}»'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(
                Icons.edit_outlined,
                color: Colors.lightBlueAccent,
              ),
              title: const Text('Редактировать'),
              onTap: () => Navigator.pop(dialogContext, 'edit'),
            ),
            ListTile(
              leading: const Icon(
                Icons.create_new_folder_outlined,
                color: Colors.greenAccent,
              ),
              title: const Text('Добавить подпапку'),
              onTap: () => Navigator.pop(dialogContext, 'add'),
            ),
            ListTile(
              leading: const Icon(
                Icons.add_circle_outline,
                color: Colors.greenAccent,
              ),
              title: const Text('Добавить изделие'),
              onTap: () => Navigator.pop(dialogContext, 'addProduct'),
            ),
            ListTile(
              leading: const Icon(
                Icons.arrow_upward,
                color: Colors.greenAccent,
              ),
              title: const Text('Выше'),
              onTap: () => Navigator.pop(dialogContext, 'up'),
            ),
            ListTile(
              leading: const Icon(
                Icons.arrow_downward,
                color: Colors.greenAccent,
              ),
              title: const Text('Ниже'),
              onTap: () => Navigator.pop(dialogContext, 'down'),
            ),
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
    if (!mounted || action == null) return;
    switch (action) {
      case 'edit':
        await showProductCategoryForm(context, store, category: brand);
      case 'add':
        await showProductCategoryForm(context, store, parentId: brand.id);
      case 'addProduct':
        await _addProductToCategory(brand.id);
      case 'up':
        await store.moveProductCategory(brand.id, -1);
      case 'down':
        await store.moveProductCategory(brand.id, 1);
      case 'move':
        await _moveSelectorFolder(brand);
      case 'delete':
        await _deleteSelectorFolder(brand);
    }
    _syncSelectionFromStore();
  }

  Future<void> _moveSelectorFolder(ProductCategory folder) async {
    final store = widget.store;
    final excluded = store.productCategoryDescendantIds(folder.id)
      ..add(folder.id);
    final available = store.productCategories
        .where((c) => !excluded.contains(c.id))
        .toList();
    if (!mounted) return;
    // '' — корень, null — отмена: раньше отмена ошибочно перемещала
    // папку в корень (moveProductCategoryToParent с null).
    final picked = await showCatalogParentPicker(
      context,
      title: 'Куда переместить папку?',
      available: available,
    );
    if (picked == null || !mounted) return;
    await store.moveProductCategoryToParent(
      folder.id,
      picked.isEmpty ? null : picked,
    );
  }

  Future<void> _deleteSelectorFolder(ProductCategory folder) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Удалить папку?'),
        content: Text(
          'Папка «${folder.name}» и все её подпапки будут удалены. '
          'Изделия останутся, но станут «без папки».',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    await widget.store.deleteProductCategory(folder.id);
    if (!mounted) return;
    // Сбросить выбор начиная с удалённой папки вниз по цепочке;
    // _syncSelectionFromStore дополнительно уберёт висячие ссылки.
    setState(() {
      if (_selectedBrand?.id == folder.id) {
        _selectedBrand = null;
        _selectedModel = null;
        _selectedEngine = null;
        _engineNote = null;
        _productsForEngine = [];
        _selectedProduct = null;
      } else if (_selectedModel?.id == folder.id) {
        _selectedModel = null;
        _selectedEngine = null;
        _engineNote = null;
        _productsForEngine = [];
        _selectedProduct = null;
      } else if (_selectedEngine?.id == folder.id) {
        _selectedEngine = null;
        _engineNote = null;
        _productsForEngine = [];
        _selectedProduct = null;
      }
    });
  }

  /// Long-press меню изделия в селекторе: открыть / редактировать /
  /// переместить в папку / удалить (с подтверждением).
  Future<void> _showSelectorProductMenu(Product product) async {
    HapticFeedback.mediumImpact();
    final store = widget.store;
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('«${product.name}»'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(
                Icons.open_in_new_rounded,
                color: Colors.lightBlueAccent,
              ),
              title: const Text('Открыть карточку'),
              onTap: () => Navigator.pop(dialogContext, 'open'),
            ),
            ListTile(
              leading: const Icon(
                Icons.edit_outlined,
                color: Colors.lightBlueAccent,
              ),
              title: const Text('Редактировать'),
              onTap: () => Navigator.pop(dialogContext, 'edit'),
            ),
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
    if (!mounted || action == null) return;
    switch (action) {
      case 'open':
        _onProductTap(product);
      case 'edit':
        final saved = await Navigator.push<bool>(
          context,
          MaterialPageRoute<bool>(
            builder: (_) => ProductEditorScreen(product: product),
          ),
        );
        if (saved == true && mounted) await store.reload();
        _syncSelectionFromStore();
      case 'move':
        final picked = await showCatalogParentPicker(
          context,
          title: 'Куда переместить изделие?',
          available: store.productCategories.toList(),
        );
        if (picked == null || !mounted) return;
        final targetId = picked.isEmpty ? null : picked;
        final isPrimary = product.categoryId == targetId;
        final newCategoryId = isPrimary ? null : product.categoryId;
        final newCompatIds = product.compatibleCategoryIds
            .where((id) => id != targetId)
            .toList();
        await store.saveProduct(
          product.copyWith(
            categoryId: newCategoryId,
            clearCategory: isPrimary,
            compatibleCategoryIds: [
              ...newCompatIds,
              if (targetId != null) targetId,
            ],
          ),
        );
        _syncSelectionFromStore();
      case 'delete':
        final confirm = await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Удалить изделие?'),
            content: Text(
              'Изделие «${product.name}» будет удалено безвозвратно.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Удалить'),
              ),
            ],
          ),
        );
        if (confirm != true || !mounted) return;
        await store.deleteProduct(product);
        _syncSelectionFromStore();
    }
  }

  Widget _buildBrandLogo(ProductCategory brand) {
    final assetPath = _getBrandAssetPath(brand.name);
    final isSelected = _selectedBrand?.id == brand.id;

    final isEgrPlaceholder = _brandKey(brand.name) == 'egr';
    // Кастомное фото папки (галерея/камера или встроенная иконка из
    // редактора) важнее PNG по имени марки: раньше оно здесь вообще
    // не показывалось, и смена фото в селекторе выглядела сломанной.
    final hasCustomPhoto = brand.photo != null && brand.photo!.isNotEmpty;
    final photoAsset = catalogCategoryPhotoAsset(brand.photo);

    // Раньше у плитки марки не было обработчика нажатия (в отличие от
    // моделей/двигателей на InkWell) - из-за этого тапы в «1. Марка»
    // не срабатывали. Теперь плитка обрабатывает нажатие через InkWell.
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _onBrandTap(brand),
        onLongPress: () => _showSelectorFolderMenu(brand),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: double.infinity,
          height: 80,
          decoration: catalogTileDecoration(
            context,
            baseColor: _selCardBase,
            borderColor: isSelected ? _selAccent : _selBorder,
            borderWidth: isSelected ? 2.5 : 1.5,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Logo image
                Center(
                  // 17-я позиция EGR: аккуратная стандартная иконка-заглушка
                  // вместо отсутствующего PNG. У остальных марок PNG - только
                  // картинка, название марки всегда под ней (2-3 строки).
                  child: hasCustomPhoto
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              height: 44,
                              width: 80,
                              child: photoAsset != null
                                  ? Image.asset(
                                      photoAsset,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, __, ___) =>
                                          _buildBrandFallback(brand),
                                    )
                                  : StoredImage(
                                      fileName: brand.photo!,
                                      folder:
                                          PhotoService.categoryPhotosDirName,
                                      fit: BoxFit.cover,
                                    ),
                            ),
                            const SizedBox(height: 4),
                            // Title: 2-3 line wrap, large contrast white
                            Expanded(
                              child: Text(
                                brand.name,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: _selText,
                                  height: 1.3,
                                ),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        )
                      : isEgrPlaceholder
                      ? _buildBrandFallback(brand)
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset(
                              assetPath,
                              height: 44,
                              width: 80,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) =>
                                  _buildBrandFallback(brand),
                            ),
                            const SizedBox(height: 4),
                            // Title: 2-3 line wrap, large contrast white
                            Expanded(
                              child: Text(
                                brand.name,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: _selText,
                                  height: 1.3,
                                ),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                ),
                // Selection overlay
                if (isSelected)
                  Container(
                    decoration: BoxDecoration(
                      color: _selAccent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                // Checkmark
                if (isSelected)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: _selAccent,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: _selAccent.withValues(alpha: 0.4),
                            blurRadius: 6,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.check,
                        size: 16,
                        color: AppTheme.onColor(_selAccent),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBrandFallback(ProductCategory brand) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        FolderIcon(
          iconKey: brand.icon,
          colorValue: brand.colorValue,
          settings: context.read<AppStore>().settings,
          size: 36,
        ),
        const SizedBox(height: 4),
        Text(
          brand.name,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: _selTextSecondary,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildModelCard(ProductCategory model) {
    final assetPath = _getModelAssetPath(model.name);
    final modelPhotoAsset = catalogCategoryPhotoAsset(model.photo);
    final modelHasPhoto = model.photo != null && model.photo!.isNotEmpty;
    final isSelected = _selectedModel?.id == model.id;
    final hasEngineChildren = widget.store
        .productSubcategories(model.id)
        .isNotEmpty;

    return SizedBox(
      width: double.infinity,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          // Тап активен всегда: модель без двигателей открывает шаг
          // двигателя с пустым состоянием и кнопкой добавления, а не
          // «мёртвую» плитку с onTap: null.
          onTap: () => _onModelTap(model),
          onLongPress: () => _showSelectorFolderMenu(model),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: catalogTileDecoration(
              context,
              baseColor: _selCardBase,
              borderColor: isSelected ? _selAccent : _selBorder,
              borderWidth: isSelected ? 2.5 : 1.5,
            ),
            child: Row(
              children: [
                // Photo (left)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 80,
                    height: 60,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(
                          assetPath,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              _buildModelFallback(model),
                        ),
                        if (isSelected)
                          Container(
                            decoration: BoxDecoration(
                              color: _SelectorColors.accent.withValues(
                                alpha: 0.15,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                // Info (right)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        model.name,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: isSelected
                              ? _SelectorColors.accent
                              : _SelectorColors.textPrimary,
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (hasEngineChildren) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Выберите двигатель →',
                          style: TextStyle(
                            fontSize: 11,
                            color: _SelectorColors.textMuted,
                          ),
                        ),
                      ] else
                        Text(
                          'Двигателей не найдено',
                          style: TextStyle(
                            fontSize: 11,
                            color: _SelectorColors.warning,
                          ),
                        ),
                    ],
                  ),
                ),
                // Chevron (bottom right)
                if (hasEngineChildren)
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 24,
                    color: isSelected
                        ? _SelectorColors.accent
                        : _SelectorColors.textMuted,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModelFallback(ProductCategory model) {
    return Container(
      color: _SelectorColors.cardBorder.withValues(alpha: 0.3),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FolderIcon(
              iconKey: model.icon,
              colorValue: model.colorValue,
              settings: context.read<AppStore>().settings,
              size: 28,
            ),
            const SizedBox(height: 2),
            Text(
              model.name,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: _SelectorColors.textSecondary,
              ),
              textAlign: TextAlign.center,
              maxLines: 3,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEngineItem(ProductCategory engine) {
    final isSelected = _selectedEngine?.id == engine.id;
    final products = widget.store.products
        .where(
          (p) =>
              p.categoryId == engine.id ||
              p.compatibleCategoryIds.contains(engine.id),
        )
        .toList();
    final hasProducts = products.isNotEmpty;
    final name = engine.name.replaceFirst(' ⚠ нет даунпайпов', '');

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: hasProducts ? () => _onEngineTap(engine) : null,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: catalogTileDecoration(
            context,
            baseColor: _SelectorColors.cardBg,
            borderColor: isSelected
                ? _SelectorColors.accent
                : _SelectorColors.cardBorder,
            borderWidth: isSelected ? 2 : 1,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: isSelected
                            ? _SelectorColors.accent
                            : hasProducts
                            ? _SelectorColors.textPrimary
                            : _SelectorColors.textMuted,
                      ),
                    ),
                    if (!hasProducts)
                      Text(
                        'Нет доступных изделий',
                        style: TextStyle(
                          fontSize: 11,
                          color: _SelectorColors.warning,
                        ),
                      ),
                  ],
                ),
              ),
              if (hasProducts) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _SelectorColors.accent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${products.length} издел.',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: _SelectorColors.accent,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  isSelected ? Icons.expand_less : Icons.chevron_right_rounded,
                  size: 22,
                  color: isSelected
                      ? _SelectorColors.accent
                      : _SelectorColors.textMuted,
                ),
              ] else
                Icon(
                  Icons.block_rounded,
                  size: 20,
                  color: _SelectorColors.warning,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProductTile(Product product) {
    final isSelected = _selectedProduct?.id == product.id;
    final hasStock = product.stock > 0;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _onProductTap(product),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: catalogTileDecoration(
            context,
            baseColor: _SelectorColors.cardBg,
            borderColor: isSelected
                ? _SelectorColors.accent
                : _SelectorColors.cardBorder,
            borderWidth: isSelected ? 2 : 1,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              // Thumbnail
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: product.photos.isEmpty
                    ? Container(
                        width: 56,
                        height: 56,
                        color: _SelectorColors.cardBorder.withValues(
                          alpha: 0.3,
                        ),
                        child: Center(
                          child: Icon(
                            Icons.inventory_2_outlined,
                            size: 24,
                            color: _SelectorColors.textMuted,
                          ),
                        ),
                      )
                    : SizedBox(
                        width: 56,
                        height: 56,
                        child: StoredImage(
                          fileName: product.photos.first,
                          fit: BoxFit.cover,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              // Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      product.name,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isSelected
                            ? _SelectorColors.accent
                            : _SelectorColors.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (product.article.isNotEmpty)
                      Text(
                        'Артикул: ${product.article}',
                        style: TextStyle(
                          fontSize: 11,
                          color: _SelectorColors.textMuted,
                        ),
                      ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: hasStock
                                ? Colors.greenAccent.withValues(alpha: 0.15)
                                : _SelectorColors.error.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            hasStock
                                ? 'В наличии: ${fmt(product.stock)}'
                                : 'Нет в наличии',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: hasStock
                                  ? Colors.greenAccent
                                  : _SelectorColors.error,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          money(product.effectiveRegularPrice),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: Colors.greenAccent,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // Chevron/Selection
              if (isSelected)
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: _SelectorColors.accent,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check,
                    size: 16,
                    color: _SelectorColors.bgStart,
                  ),
                )
              else
                Icon(
                  Icons.chevron_right_rounded,
                  size: 22,
                  color: _SelectorColors.textMuted,
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _SelectorColors.bgStart,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new,
            color: _SelectorColors.textPrimary,
          ),
          onPressed: widget.onBackToCatalog,
        ),
        title: const Text(
          'Подбор изделия',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: _SelectorColors.textPrimary,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(
              Icons.refresh_rounded,
              color: _SelectorColors.textPrimary,
            ),
            tooltip: 'Сбросить выбор',
            onPressed: _clearSelection,
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_SelectorColors.bgStart, _SelectorColors.bgEnd],
          ),
        ),
        child: Column(
          children: [
            // Search bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                controller: _searchController,
                style: const TextStyle(color: _SelectorColors.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Поиск по номеру пайпа (например, 25)',
                  hintStyle: TextStyle(color: _SelectorColors.textMuted),
                  prefixIcon: Icon(
                    Icons.search,
                    color: _SelectorColors.textMuted,
                  ),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: Icon(
                            Icons.clear,
                            color: _SelectorColors.textMuted,
                          ),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: Icon(
                                Icons.qr_code_scanner_rounded,
                                color: _SelectorColors.accent,
                              ),
                              tooltip: 'Сканировать QR/штрихкод',
                              onPressed: () {
                                // TODO: Implement scanner
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Сканер будет добавлен в следующем обновлении',
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                  filled: true,
                  fillColor: _SelectorColors.cardBg,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: _SelectorColors.cardBorder,
                      width: 1.5,
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: _SelectorColors.cardBorder,
                      width: 1.5,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: _SelectorColors.accent,
                      width: 2,
                    ),
                  ),
                ),
                onChanged: (v) =>
                    setState(() => _searchQuery = v.trim().toLowerCase()),
                onSubmitted: (_) {},
              ),
            ),

            // Selection steps
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Step 1: Brand (4 columns)
                    _buildStepHeader(
                      title: '1. Марка',
                      icon: Icons.directions_car_filled_rounded,
                      subtitle: _selectedBrand != null
                          ? 'Выбрано: ${_selectedBrand!.name}'
                          : 'Выберите марку автомобиля',
                    ),
                    const SizedBox(height: 12),
                    SizeTransition(
                      sizeFactor: CurvedAnimation(
                        parent: _brandAnimController,
                        curve: Curves.easeOutCubic,
                      ),
                      axisAlignment: -1.0,
                      child: _buildBrandGrid(),
                    ),

                    const SizedBox(height: 24),

                    // Step 2: Model (2 columns)
                    _buildStepHeader(
                      title: '2. Модель',
                      icon: Icons.model_training_rounded,
                      subtitle: _selectedBrand == null
                          ? 'Сначала выберите марку'
                          : _selectedModel != null
                          ? 'Выбрано: ${_selectedModel!.name}'
                          : 'Модель не выбрана',
                    ),
                    const SizedBox(height: 12),
                    SizeTransition(
                      sizeFactor: CurvedAnimation(
                        parent: _modelAnimController,
                        curve: Curves.easeOutCubic,
                      ),
                      axisAlignment: -1.0,
                      child: _selectedBrand == null
                          ? _buildDisabledState('Сначала выберите марку')
                          : _models.isEmpty
                          ? _buildEmptyState('Моделей не найдено')
                          : _buildModelGrid(),
                    ),

                    const SizedBox(height: 24),

                    // Step 3: Engine
                    _buildStepHeader(
                      title: '3. Двигатель',
                      icon: Icons.engineering_rounded,
                      subtitle: _selectedModel == null
                          ? 'Сначала выберите модель'
                          : _selectedEngine != null
                          ? 'Выбрано: ${_selectedEngine!.name.replaceFirst(" ⚠ нет даунпайпов", "")}'
                          : 'Двигатель не выбран',
                    ),
                    const SizedBox(height: 12),
                    SizeTransition(
                      sizeFactor: CurvedAnimation(
                        parent: _engineAnimController,
                        curve: Curves.easeOutCubic,
                      ),
                      axisAlignment: -1.0,
                      child: _selectedModel == null
                          ? _buildDisabledState('Сначала выберите модель')
                          : _engines.isEmpty
                          ? _buildEmptyState('Двигателей не найдено')
                          : _buildEngineList(),
                    ),

                    // Product list for selected engine
                    if (_selectedEngine != null &&
                        _productsForEngine.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      SizeTransition(
                        sizeFactor: CurvedAnimation(
                          parent: _productAnimController,
                          curve: Curves.easeOutCubic,
                        ),
                        axisAlignment: -1.0,
                        child: _buildProductList(),
                      ),
                    ],

                    // Product detail
                    if (_selectedProduct != null) ...[
                      const SizedBox(height: 24),
                      _buildProductDetail(_selectedProduct!),
                    ],

                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStepHeader({
    required String title,
    required IconData icon,
    required String subtitle,
  }) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: _SelectorColors.accent.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 20, color: _SelectorColors.accent),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: _SelectorColors.textPrimary,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: _SelectorColors.textMuted,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDisabledState(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _SelectorColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _SelectorColors.cardBorder, width: 1.5),
      ),
      child: Center(
        child: Text(
          message,
          style: TextStyle(fontSize: 14, color: _SelectorColors.textMuted),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  Widget _buildEmptyState(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _SelectorColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _SelectorColors.cardBorder, width: 1.5),
      ),
      child: Center(
        child: Text(
          message,
          style: TextStyle(fontSize: 14, color: _SelectorColors.warning),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  Widget _buildBrandGrid() {
    final filtered = _searchQuery.isEmpty
        ? _brands
        : _brands
              .where((c) => c.name.toLowerCase().contains(_searchQuery))
              .toList();

    if (filtered.isEmpty) {
      return _buildEmptyState('Марок не найдено');
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        childAspectRatio: 1.3,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: filtered.length,
      itemBuilder: (_, i) => _buildBrandLogo(filtered[i]),
    );
  }

  Widget _buildModelGrid() {
    final filtered = _searchQuery.isEmpty
        ? _models
        : _models
              .where((c) => c.name.toLowerCase().contains(_searchQuery))
              .toList();

    if (filtered.isEmpty) {
      return _buildEmptyState('Моделей не найдено');
    }

    return Column(
      children: [
        // Grid with 2 columns
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            childAspectRatio: 1.6,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
          ),
          itemCount: filtered.length - (filtered.length % 2),
          itemBuilder: (_, i) => _buildModelCard(filtered[i]),
        ),
        // Last odd item - full width
        if (filtered.length.isOdd)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _buildModelCard(filtered.last),
          ),
      ],
    );
  }

  Widget _buildEngineList() {
    final filtered = _searchQuery.isEmpty
        ? _engines
        : _engines
              .where((c) => c.name.toLowerCase().contains(_searchQuery))
              .toList();

    if (filtered.isEmpty) {
      return _buildEmptyState('Двигателей не найдено');
    }

    return Column(
      children: filtered
          .map(
            (e) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _buildEngineItem(e),
            ),
          )
          .toList(),
    );
  }

  Widget _buildProductList() {
    final filtered = _searchQuery.isEmpty
        ? _productsForEngine
        : _productsForEngine
              .where(
                (p) =>
                    p.name.toLowerCase().contains(_searchQuery) ||
                    p.article.toLowerCase().contains(_searchQuery),
              )
              .toList();

    return Container(
      decoration: BoxDecoration(
        color: _SelectorColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _SelectorColors.cardBorder, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: _SelectorColors.accent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.list_alt_rounded,
                    size: 18,
                    color: _SelectorColors.accent,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'Изделия (${filtered.length})',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: _SelectorColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          ...filtered.map((p) => _buildProductTile(p)).toList(),
        ],
      ),
    );
  }

  Widget _buildProductDetail(Product product) {
    final store = widget.store;
    final hasStock = product.stock > 0;

    return Container(
      decoration: BoxDecoration(
        color: _SelectorColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _SelectorColors.cardBorder, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(
                    Icons.arrow_back_ios_new,
                    size: 20,
                    color: _SelectorColors.textSecondary,
                  ),
                  onPressed: () => setState(() => _selectedProduct = null),
                  tooltip: 'К списку изделий',
                ),
                Expanded(
                  child: Text(
                    product.name,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: _SelectorColors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (product.article.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _SelectorColors.accent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Артикул: ${product.article}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _SelectorColors.accent,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Photo carousel
          if (product.photos.isNotEmpty) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: PhotoCarousel(photos: product.photos, height: 220),
            ),
          ],

          const SizedBox(height: 16),

          // Prices
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: _PriceTile(
                    label: 'Розница',
                    value: money(product.effectiveRegularPrice),
                    color: Colors.greenAccent,
                  ),
                ),
                const SizedBox(width: 12),
                if (product.wholesalePrice != null &&
                    product.wholesalePrice! > 0)
                  Expanded(
                    child: _PriceTile(
                      label: 'Опт',
                      value: money(product.wholesalePrice!),
                      color: Colors.blueAccent,
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Description sections
          if (product.description.isNotEmpty) ...[
            _buildDescriptionSection(
              'ИНФОРМАЦИЯ ДЛЯ КЛИЕНТА',
              product.description,
              Icons.person_outline_rounded,
            ),
            const SizedBox(height: 12),
          ],

          // Work items (salary)
          if (product.workItems.isNotEmpty) ...[
            _buildDescriptionSection(
              'ИНФОРМАЦИЯ ДЛЯ ИЗГОТОВЛЕНИЯ',
              product.workItems
                  .map((w) => '${w.name}: ${money(w.amount)}')
                  .join('\n'),
              Icons.precision_manufacturing_rounded,
            ),
            const SizedBox(height: 12),
          ],

          // Components (materials)
          if (product.components.isNotEmpty) ...[
            _buildDescriptionSection(
              'МАТЕРИАЛЫ И КОМПОНЕНТЫ',
              product.components
                  .map((c) {
                    final material = store.materialById(c.materialId);
                    return '• ${material?.name ?? c.materialName}: ${fmt(c.quantity)} ${c.unit} × ${money(material?.price ?? c.price)} = ${money(c.amount)}';
                  })
                  .join('\n'),
              Icons.layers_outlined,
            ),
            const SizedBox(height: 12),
          ],

          // Edit button
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Редактировать изделие'),
                style: FilledButton.styleFrom(
                  backgroundColor: _SelectorColors.accent,
                  foregroundColor: _SelectorColors.bgStart,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onPressed: () async {
                  final saved = await Navigator.push<bool>(
                    context,
                    MaterialPageRoute<bool>(
                      builder: (_) => ProductEditorScreen(product: product),
                    ),
                  );
                  if (saved == true && mounted) await store.reload();
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDescriptionSection(String title, String content, IconData icon) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _SelectorColors.cardBorder.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _SelectorColors.cardBorder.withValues(alpha: 0.5),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: _SelectorColors.accent),
                const SizedBox(width: 6),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _SelectorColors.accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              content,
              style: TextStyle(
                fontSize: 13,
                color: _SelectorColors.textSecondary,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}


// Вспомогательный виджет: показываем изделия без папок
Widget _productsOnlyView(BuildContext context, List<Product> products, ColorScheme scheme, {bool isRoot = false}) {
  final store = context.read<AppStore>();
  final isCompact = store.settings.catalogCompactView;
  return Column(
    children: isRoot && !products.isEmpty ? [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _addFolderHere(store),
                icon: const Icon(Icons.create_new_folder_outlined),
                label: const Text('Добавить папку'),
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
    ] : [],
    children: [
      if (products.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
          child: Text(
            'ИЗДЕЛИЯ',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface.withValues(alpha: 0.5),
            ),
          ),
        ),
        ...products.map(
          (p) => isCompact
              ? _ProductCompactCard(
                  product: p,
                  shortages: findShortages(p, store).length,
                  onTap: () => _openDetail(p),
                  onEdit: () => _openEditor(store, p),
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
      ] else ...[
        const SizedBox(height: 16),
      ],
    ],
  );
}


class _PriceTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _PriceTile({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
