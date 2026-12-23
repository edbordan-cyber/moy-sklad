import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../models/product_category.dart';
import '../services/photo_service.dart';
import '../theme.dart';
import 'folder_icon.dart';
import 'widgets.dart';

/// Открывает форму создания/редактирования папки каталога.
/// [parentId] — родительская папка для новой папки (null — корень).
Future<void> showProductCategoryForm(
  BuildContext context,
  AppStore store, {
  ProductCategory? category,
  String? parentId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) =>
        ProductCategoryFormSheet(category: category, parentId: parentId),
  );
}

/// Форма создания / редактирования папки: название, иконка, цвет.
class ProductCategoryFormSheet extends StatefulWidget {
  final ProductCategory? category;
  final String? parentId;

  const ProductCategoryFormSheet({super.key, this.category, this.parentId});

  @override
  State<ProductCategoryFormSheet> createState() =>
      _ProductCategoryFormSheetState();
}

class _ProductCategoryFormSheetState extends State<ProductCategoryFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late String _iconKey;
  int? _colorValue;
  String? _photo;
  final Set<String> _newPhotos = {};
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.category?.name ?? '');
    _iconKey = widget.category?.icon ?? 'folder';
    _colorValue = widget.category?.colorValue;
    _photo = widget.category?.photo;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _discardNewPhotos() {
    for (final name in _newPhotos) {
      PhotoService.instance.deleteCategoryPhoto(name);
    }
    _newPhotos.clear();
  }

  Future<void> _addPhoto(ImageSource source) async {
    try {
      final picked = source == ImageSource.camera
          ? [await PhotoService.instance.pickFromCamera()]
          : await PhotoService.instance.pickFromGallery();
      final file = picked.whereType<XFile>().firstOrNull;
      if (file == null) return;
      final name = await PhotoService.instance.copyCategoryImage(file);
      _newPhotos.add(name);
      if (!mounted) return;
      setState(() => _photo = name);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Не удалось добавить фото: $e')));
    }
  }

  Future<void> _removePhoto() async {
    if (_photo != null && _newPhotos.contains(_photo)) {
      await PhotoService.instance.deleteCategoryPhoto(_photo!);
      _newPhotos.remove(_photo);
    }
    if (!mounted) return;
    setState(() => _photo = null);
  }

  /// Выбрать встроенную иконку марки (assets/images/brands/N_*.png).
  /// Значение хранится в том же поле photo ('brands/N_*.png'), поэтому
  /// отдельная колонка/миграция БД не нужны; превью и карточки находят
  /// картинку через asset-fallback StoredImage.
  Future<void> _selectBuiltinBrand(String value) async {
    if (_photo != null && _newPhotos.contains(_photo)) {
      await PhotoService.instance.deleteCategoryPhoto(_photo!);
      _newPhotos.remove(_photo);
    }
    if (!mounted) return;
    setState(() => _photo = value);
  }

  Future<void> _save(AppStore store) async {
    if (!_formKey.currentState!.validate()) return;
    final isNew = widget.category == null;
    final parentId = isNew ? widget.parentId : widget.category!.parentId;
    final parent = parentId == null
        ? null
        : store.productCategoryById(parentId);
    final level = parent == null ? 0 : store.productCategoryDepth(parent) + 1;
    final siblings = store.productSubcategories(parentId);
    final nextOrder = siblings.isEmpty
        ? 0
        : siblings.map((c) => c.sortOrder).reduce((a, b) => a > b ? a : b) + 1;
    final result = isNew
        ? ProductCategory.create(
            name: _name.text,
            parentId: parentId,
            level: level,
            icon: _iconKey,
            colorValue: _colorValue,
            sortOrder: nextOrder,
            photo: _photo,
          )
        : widget.category!.copyWith(
            name: _name.text,
            icon: _iconKey,
            colorValue: _colorValue,
            clearColor: _colorValue == null,
            photo: _photo,
            clearPhoto: _photo == null && widget.category?.photo != null,
          );
    await store.saveProductCategory(result);
    _saved = true;
    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final parentId = widget.category == null
        ? widget.parentId
        : widget.category!.parentId;
    final parentName = parentId == null
        ? 'Корень каталога'
        : store.productCategoryById(parentId)?.name ?? 'Корень каталога';

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.category == null ? 'Новая папка' : 'Редактировать папку',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Родитель: $parentName',
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _name,
                autofocus: widget.category == null,
                decoration: InputDecoration(
                  labelText: 'Название папки',
                  hintText: widget.category == null
                      ? 'Например: Audi, Q7, 4M (2015–2023)'
                      : null,
                ),
                validator: (value) =>
                    (value ?? '').trim().isEmpty ? 'Введите название' : null,
              ),

              const SizedBox(height: 20),
              const SectionTitle('Обложка папки (фото)'),
              const SizedBox(height: 10),
              if (_photo != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 96,
                        height: 96,
                        child: StoredImage(
                          fileName: _photo!,
                          folder: PhotoService.categoryPhotosDirName,
                          fit: BoxFit.cover,
                        ),
                      ),
                      Positioned(
                        right: 4,
                        top: 4,
                        child: CircleAvatar(
                          radius: 16,
                          backgroundColor: Colors.black54,
                          child: IconButton(
                            icon: const Icon(
                              Icons.close_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                            onPressed: _removePhoto,
                            tooltip: 'Сбросить иконку',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _removePhoto,
                        icon: Icon(
                          Icons.close_rounded,
                          color: Theme.of(context).colorScheme.danger,
                          size: 18,
                        ),
                        label: const Text('Сбросить иконку'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Theme.of(context).colorScheme.danger,
                          side: BorderSide(
                            color: Theme.of(context).colorScheme.danger.withValues(alpha: 0.6),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ),
                  ],
                ),
              ] else
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _addPhoto(ImageSource.gallery),
                        icon: const Icon(
                          Icons.photo_library_outlined,
                          size: 18,
                        ),
                        label: const Text('Выбрать из галереи'),
                        style: OutlinedButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _addPhoto(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined, size: 18),
                        label: const Text('Сделать фото'),
                        style: OutlinedButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 20),
              const SectionTitle('Встроенная иконка марки (16 PNG)'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: kBuiltinBrandIcons.map((entry) {
                  final value = entry.$1;
                  final label = entry.$2;
                  final selected = _photo == value;
                  final scheme = Theme.of(context).colorScheme;
                  return GestureDetector(
                    onTap: () => _selectBuiltinBrand(value),
                    behavior: HitTestBehavior.opaque,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 72,
                          height: 52,
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest
                                .withValues(alpha: 0.3),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: selected
                                  ? scheme.primary
                                  : scheme.outline.withValues(alpha: 0.3),
                              width: selected ? 2 : 1,
                            ),
                          ),
                          child: Image.asset(
                            'assets/images/$value',
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => FolderIcon(
                              iconKey: 'car',
                              colorValue: _colorValue,
                              settings:
                                  context.read<AppStore>().settings,
                              size: 36,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(label, style: const TextStyle(fontSize: 10)),
                      ],
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
              const SectionTitle('Иконка папки'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: kFolderIcons.map((entry) {
                  final key = entry.$1;
                  final label = entry.$2;
                  final selected = _iconKey == key;
                  return GestureDetector(
                    onTap: () => setState(() => _iconKey = key),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: selected
                                  ? Theme.of(context).colorScheme.primary
                                  : Colors.transparent,
                              width: 2,
                            ),
                          ),
                          child: FolderIcon(
                            iconKey: key,
                            colorValue: _colorValue,
                            settings: context.read<AppStore>().settings,
                            size: 44,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(label, style: const TextStyle(fontSize: 10)),
                      ],
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
              const SectionTitle('Цвет папки'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: kFolderColors.map((value) {
                  final selected = _colorValue == value;
                  return GestureDetector(
                    onTap: () => setState(() => _colorValue = value),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: value == null
                            ? AppTheme.gradient(
                                AppThemeKind.values[store.settings.themeIndex %
                                    AppThemeKind.values.length],
                              )
                            : null,
                        color: value == null ? null : Color(value),
                        border: Border.all(
                          color: selected
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.outline
                                    .withValues(alpha: 0.4),
                          width: selected ? 3 : 1,
                        ),
                      ),
                      child: value == null
                          ? const Icon(
                              Icons.auto_awesome,
                              size: 16,
                              color: Colors.white,
                            )
                          : null,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              Text(
                _colorValue == null
                    ? 'Цвет темы (градиент оформления)'
                    : 'Собственный цвет папки',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: 0.6),
                ),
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
                      onPressed: () => _save(store),
                      icon: const Icon(Icons.save_outlined),
                      label: Text(
                        widget.category == null ? 'Создать' : 'Сохранить',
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

/// Панель управления деревом папок каталога (полный список, любая глубина).
class ProductCategoryEditorSheet extends StatefulWidget {
  final AppStore store;

  const ProductCategoryEditorSheet({super.key, required this.store});

  @override
  State<ProductCategoryEditorSheet> createState() =>
      _ProductCategoryEditorSheetState();
}

class _ProductCategoryEditorSheetState
    extends State<ProductCategoryEditorSheet> {
  Future<void> _deleteCategory(ProductCategory cat) async {
    final subfolders = widget.store.productSubcategories(cat.id).length;
    final items = widget.store.productsInSubtree(cat.id);
    final ok = await confirmAction(
      context,
      title: 'Удалить папку?',
      message: subfolders > 0 || items > 0
          ? 'Подпапок: $subfolders, изделий: $items. Изделия останутся в каталоге без папки.'
          : 'Папка «${cat.name}» будет удалена.',
      confirmLabel: 'Удалить',
      danger: true,
    );
    if (!ok || !mounted) return;
    await widget.store.deleteProductCategory(cat.id);
  }

  Widget _buildTree(List<ProductCategory> cats, int depth) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: cats.map((cat) {
        final children = widget.store.productSubcategories(cat.id);
        final count = widget.store.productsInSubtree(cat.id);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: EdgeInsets.only(left: depth * 24.0, right: 8),
              leading: FolderIcon(
                iconKey: cat.icon,
                colorValue: cat.colorValue,
                settings: widget.store.settings,
                size: 36,
              ),
              title: Text(
                cat.name,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              subtitle: Text(
                'Изделий в поддереве: $count',
                style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.add, size: 18),
                    tooltip: 'Добавить подпапку',
                    onPressed: () => showProductCategoryForm(
                      context,
                      widget.store,
                      parentId: cat.id,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    tooltip: 'Редактировать',
                    onPressed: () => showProductCategoryForm(
                      context,
                      widget.store,
                      category: cat,
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.delete_outline,
                      color: Theme.of(context).colorScheme.danger,
                      size: 18,
                    ),
                    tooltip: 'Удалить',
                    onPressed: () => _deleteCategory(cat),
                  ),
                ],
              ),
            ),
            if (children.isNotEmpty) _buildTree(children, depth + 1),
          ],
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Папки каталога',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            Text(
              'Марка → Модель → Год/поколение → варианты изделий',
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            if (widget.store.productCategories.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'Папок пока нет. Добавьте первую (например, марку автомобиля).',
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              )
            else
              _buildTree(widget.store.productSubcategories(null), 0),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Закрыть'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () =>
                        showProductCategoryForm(context, widget.store),
                    icon: const Icon(Icons.add),
                    label: const Text('Новая папка'),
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
