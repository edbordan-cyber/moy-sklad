import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../models/material_category.dart';
import '../utils.dart';
import '../theme.dart';
import 'widgets.dart';

/// Форма создания / редактирования категории материалов.
class MaterialCategoryFormSheet extends StatefulWidget {
  final MaterialCategory? category;

  const MaterialCategoryFormSheet({super.key, this.category});

  @override
  State<MaterialCategoryFormSheet> createState() =>
      _MaterialCategoryFormSheetState();
}

class _MaterialCategoryFormSheetState extends State<MaterialCategoryFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.category?.name ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save(AppStore store) {
    if (!_formKey.currentState!.validate()) return;
    final cat = MaterialCategory.create(name: _name.text);
    final result = widget.category == null
        ? cat
        : widget.category!.copyWith(name: _name.text);
    Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) => Padding(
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
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 18),
            TextFormField(
              controller: _name,
              autofocus: widget.category == null,
              decoration: const InputDecoration(
                labelText: 'Название категории',
              ),
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? 'Введите название' : null,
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

/// Панель управления категориями материалов.
class MaterialCategoryEditorSheet extends StatefulWidget {
  final AppStore store;

  const MaterialCategoryEditorSheet({super.key, required this.store});

  @override
  State<MaterialCategoryEditorSheet> createState() =>
      _MaterialCategoryEditorSheetState();
}

class _MaterialCategoryEditorSheetState
    extends State<MaterialCategoryEditorSheet> {
  Future<void> _openForm({MaterialCategory? category}) async {
    final result = await showModalBottomSheet<MaterialCategory?>(
      context: context,
      isScrollControlled: true,
      builder: (_) => MaterialCategoryFormSheet(category: category),
    );
    if (result == null || !mounted) return;
    await widget.store.saveMaterialCategory(result);
  }

  Future<void> _deleteCategory(MaterialCategory cat) async {
    final ok = await confirmAction(
      context,
      title: 'Удалить категорию?',
      message:
          'Материалы из категории «${cat.name}» не удалятся, они останутся без категории.',
      confirmLabel: 'Удалить',
      danger: true,
    );
    if (!ok || !mounted) return;
    await widget.store.deleteMaterialCategory(cat.id);
  }

  @override
  Widget build(BuildContext context) {
    final cats = widget.store.materialCategories;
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
              'Категории материалов',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 18),
            if (cats.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'Категорий пока нет. Добавьте первую.',
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              )
            else
              ...cats.map(
                (cat) => ListTile(
                  leading: const Icon(Icons.label_outlined),
                  title: Text(cat.name),
                  subtitle: Text(
                    '${widget.store.materials.where((m) => m.categoryId == cat.id).length} материалов',
                    style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        tooltip: 'Переименовать',
                        onPressed: () => _openForm(category: cat),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.delete_outline,
                          color: Theme.of(context).colorScheme.danger,
                          size: 20,
                        ),
                        tooltip: 'Удалить',
                        onPressed: () => _deleteCategory(cat),
                      ),
                    ],
                  ),
                ),
              ),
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
                    label: const Text('Новая категория'),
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
