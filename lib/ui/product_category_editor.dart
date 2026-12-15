import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../models/product_category.dart';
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
  late final TextEditingController _make;
  late final TextEditingController _model;
  late String _iconKey;
  int? _colorValue;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.category?.name ?? '');
    _make = TextEditingController(text: widget.category?.make ?? '');
    _model = TextEditingController(text: widget.category?.model ?? '');
    _iconKey = widget.category?.icon ?? 'folder';
    _colorValue = widget.category?.colorValue;
  }

  @override
  void dispose() {
    _name.dispose();
    _make.dispose();
    _model.dispose();
    super.dispose();
  }

  Future<void> _save(AppStore store) async {
    if (!_formKey.currentState!.validate()) return;
    final isNew = widget.category == null;
    final parentId = isNew ? widget.parentId : widget.category!.parentId;
    final parent = parentId == null
        ? null
        : store.productCategoryById(parentId);
    final level = parent == null ? 0 : store.productCategoryDepth(parent) + 1;
    final result = isNew
        ? ProductCategory.create(
            name: _name.text,
            parentId: parentId,
            level: level,
            icon: _iconKey,
            colorValue: _colorValue,
            make: _make.text.isNotEmpty ? _make.text.trim() : null,
            model: _model.text.isNotEmpty ? _model.text.trim() : null,
          )
        : widget.category!.copyWith(
            name: _name.text,
            icon: _iconKey,
            colorValue: _colorValue,
            clearColor: _colorValue == null,
            make: _make.text.isNotEmpty ? _make.text.trim() : null,
            model: _model.text.isNotEmpty ? _model.text.trim() : null,
            clearCar: _make.text.isEmpty && _model.text.isEmpty,
          );
    await store.saveProductCategory(result);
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
              const SectionTitle('Марка и модель автомобиля'),
              const SizedBox(height: 6),
              TextFormField(
                controller: _make,
                decoration: const InputDecoration(
                  labelText: 'Марка автомобиля',
                  hintText: 'Например: Audi, Volkswagen, BMW',
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _model,
                decoration: const InputDecoration(
                  labelText: 'Модель автомобиля',
                  hintText: 'Например: Q7, Passat, X5',
                ),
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
                style: const TextStyle(fontSize: 11, color: Colors.white60),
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
                    icon: const Icon(
                      Icons.delete_outline,
                      color: Colors.redAccent,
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
            const Text(
              'Марка → Модель → Год/поколение → варианты изделий',
              style: TextStyle(fontSize: 12, color: Colors.white60),
            ),
            const SizedBox(height: 18),
            if (widget.store.productCategories.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'Папок пока нет. Добавьте первую (например, марку автомобиля).',
                  style: TextStyle(color: Colors.white60),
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
