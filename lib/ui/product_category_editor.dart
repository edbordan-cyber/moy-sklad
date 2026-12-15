import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../models/product_category.dart';
import '../utils.dart';
import 'widgets.dart';

/// Форма создания / редактирования категории каталога.
class ProductCategoryFormSheet extends StatefulWidget {
  final ProductCategory? category;
  final List<ProductCategory> allCategories;

  const ProductCategoryFormSheet({
    super.key,
    this.category,
    required this.allCategories,
  });

  @override
  State<ProductCategoryFormSheet> createState() =>
      _ProductCategoryFormSheetState();
}

class _ProductCategoryFormSheetState extends State<ProductCategoryFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  int _level = 0;
  String? _parentId;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.category?.name ?? '');
    _level = widget.category?.level ?? 0;
    _parentId = widget.category?.parentId;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  List<ProductCategory> get _availableParents {
    return widget.allCategories
        .where((c) => c.level < _level && c.id != widget.category?.id)
        .toList();
  }

  void _save(AppStore store) {
    if (!_formKey.currentState!.validate()) return;
    final cat = ProductCategory.create(
      name: _name.text,
      parentId: _level > 0 ? _parentId : null,
      level: _level,
    );
    final result = widget.category == null
        ? cat
        : widget.category!.copyWith(
            name: _name.text,
            parentId: _parentId,
            level: _level,
          );
    Navigator.pop(context, result);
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
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.category == null
                    ? 'Новая категория'
                    : 'Редактировать категорию',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _name,
                autofocus: widget.category == null,
                decoration: const InputDecoration(
                  labelText: 'Название раздела',
                ),
                validator: (value) =>
                    (value ?? '').trim().isEmpty ? 'Введите название' : null,
              ),
              const SizedBox(height: 14),
              const Text(
                'Уровень вложенности',
                style: TextStyle(fontSize: 13, color: Colors.white60),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  for (var l = 0; l < 3; l++) ...[
                    Expanded(
                      child: RadioListTile<int>(
                        title: Text(
                          ['Категория', 'Подкатегория', 'Под-подкатегория'][l],
                          style: const TextStyle(fontSize: 13),
                        ),
                        value: l,
                        groupValue: _level,
                        onChanged: (v) {
                          if (v == null) return;
                          setState(() {
                            _level = v;
                            if (v == 0) {
                              _parentId = null;
                            }
                          });
                        },
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        dense: true,
                      ),
                    ),
                  ],
                ],
              ),
              if (_level > 0) ...[
                const SizedBox(height: 8),
                const Text(
                  'Родительский раздел',
                  style: TextStyle(fontSize: 13, color: Colors.white60),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<String?>(
                  initialValue: _parentId,
                  decoration: const InputDecoration(
                    labelText: 'Родитель',
                    hintText: 'Выберите раздел',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Корень'),
                    ),
                    ..._availableParents.map(
                      (c) => DropdownMenuItem<String?>(
                        value: c.id,
                        child: Text(c.name),
                      ),
                    ),
                  ],
                  onChanged: (value) => setState(() => _parentId = value),
                ),
              ],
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
                      onPressed: () => _save(context.read<AppStore>()),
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

/// Панель управления древовидными категориями каталога.
class ProductCategoryEditorSheet extends StatefulWidget {
  final AppStore store;

  const ProductCategoryEditorSheet({super.key, required this.store});

  @override
  State<ProductCategoryEditorSheet> createState() =>
      _ProductCategoryEditorSheetState();
}

class _ProductCategoryEditorSheetState
    extends State<ProductCategoryEditorSheet> {
  Future<void> _openForm({ProductCategory? category}) async {
    final result = await showModalBottomSheet<ProductCategory?>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ProductCategoryFormSheet(
        category: category,
        allCategories: widget.store.productCategories,
      ),
    );
    if (result == null || !mounted) return;
    await widget.store.saveProductCategory(result);
  }

  Future<void> _deleteCategory(ProductCategory cat) async {
    final children = widget.store.productCategories
        .where((c) => c.parentId == cat.id)
        .toList();
    if (children.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Нельзя удалить: есть ${children.length} дочерних раздела. Сначала удалите их.',
          ),
        ),
      );
      return;
    }
    final productsInCat = widget.store.products
        .where((p) => p.categoryId == cat.id)
        .toList();
    if (productsInCat.isNotEmpty) {
      final ok = await confirmAction(
        context,
        title: 'Удалить раздел?',
        message:
            '${productsInCat.length} изделий будут отвязаны от этого раздела (останутся без раздела).',
        confirmLabel: 'Удалить',
        danger: true,
      );
      if (!ok || !mounted) return;
    } else {
      final ok = await confirmAction(
        context,
        title: 'Удалить раздел?',
        message: 'Раздел «${cat.name}» будет удалён.',
        confirmLabel: 'Удалить',
        danger: true,
      );
      if (!ok || !mounted) return;
    }
    await widget.store.deleteProductCategory(cat.id);
  }

  Widget _buildCategoryTree(List<ProductCategory> cats, int level) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: cats.map((cat) {
        final children = widget.store.productCategories
            .where((c) => c.parentId == cat.id)
            .toList();
        final productsCount = widget.store.products
            .where((p) => p.categoryId == cat.id)
            .length;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: EdgeInsets.only(left: level * 24.0, right: 8),
              leading: const Icon(Icons.folder_outlined, size: 20),
              title: Text(
                cat.name,
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
              ),
              subtitle: Text(
                'Уровень ${cat.level} • $productsCount изделий',
                style: const TextStyle(fontSize: 11, color: Colors.white60),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    tooltip: 'Редактировать',
                    onPressed: () => _openForm(category: cat),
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
            if (children.isNotEmpty) _buildCategoryTree(children, level + 1),
          ],
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cats = widget.store.productCategories;
    final roots = cats.where((c) => c.level == 0).toList();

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
              'Категории каталога',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const Text(
              'Древовидная структура: Категория → Подкатегория → Под-подкатегория',
              style: TextStyle(fontSize: 12, color: Colors.white60),
            ),
            const SizedBox(height: 18),
            if (roots.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'Разделов пока нет. Добавьте первый.',
                  style: TextStyle(color: Colors.white60),
                ),
              )
            else
              _buildCategoryTree(roots, 0),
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
                    onPressed: () => _openForm(),
                    icon: const Icon(Icons.add),
                    label: const Text('Новый раздел'),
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
