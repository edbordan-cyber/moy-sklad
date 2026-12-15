import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../models/material_item.dart';
import '../utils.dart';
import 'product_detail_screen.dart';
import 'widgets.dart';

/// Форма добавления / редактирования материала.
class MaterialEditorSheet extends StatefulWidget {
  final MaterialItem? item;

  const MaterialEditorSheet({super.key, this.item});

  @override
  State<MaterialEditorSheet> createState() => _MaterialEditorSheetState();
}

class _MaterialEditorSheetState extends State<MaterialEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _stock;
  late final TextEditingController _price;
  late final TextEditingController _threshold;
  late String _unit;
  String? _selectedCategoryId;

  static const units = ['м', 'шт', 'кг'];

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _name = TextEditingController(text: item?.name ?? '');
    _stock = TextEditingController(text: item == null ? '' : fmt(item.stock));
    _price = TextEditingController(text: item == null ? '' : fmt(item.price));
    _threshold = TextEditingController(
      text: item == null ? '0' : fmt(item.minThreshold),
    );
    _unit = item?.unit ?? units.first;
    _selectedCategoryId = item?.categoryId;
  }

  @override
  void dispose() {
    _name.dispose();
    _stock.dispose();
    _price.dispose();
    _threshold.dispose();
    super.dispose();
  }

  void _save(AppStore store) {
    if (!_formKey.currentState!.validate()) return;
    final item = MaterialItem.create(
      name: _name.text,
      unit: _unit,
      stock: parseDouble(_stock.text)!,
      price: parseDouble(_price.text)!,
      minThreshold: parseDouble(_threshold.text)!,
      categoryId: _selectedCategoryId,
      // Скрытые прежние теги совместимости сохраняем без UI.
      compatibilityTags: widget.item?.compatibilityTags ?? '',
    );
    final result = widget.item == null
        ? item
        : widget.item!.copyWith(
            name: item.name,
            unit: item.unit,
            stock: item.stock,
            price: item.price,
            minThreshold: item.minThreshold,
            categoryId: _selectedCategoryId,
            compatibilityTags: widget.item!.compatibilityTags,
          );
    Navigator.pop(context, result);
  }

  Widget _categoryDropdown(AppStore store) {
    final cats = store.materialCategories;
    return DropdownButtonFormField<String?>(
      initialValue: _selectedCategoryId,
      decoration: const InputDecoration(
        labelText: 'Категория материала',
        hintText: 'Без категории',
      ),
      items: [
        const DropdownMenuItem<String?>(
          value: null,
          child: Text('Без категории'),
        ),
        ...cats.map(
          (c) => DropdownMenuItem<String?>(value: c.id, child: Text(c.name)),
        ),
      ],
      onChanged: (value) => setState(() => _selectedCategoryId = value),
    );
  }

  /// Обратная связь компонентов: готовые изделия, использующие этот материал.
  Widget _usedInProducts(AppStore store) {
    final materialId = widget.item!.id;
    final usedIn = store.products
        .where((p) => p.components.any((c) => c.materialId == materialId))
        .toList();
    if (usedIn.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'Материал пока не используется ни в одном готовом изделии.',
          style: TextStyle(color: Colors.white60, fontSize: 13),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: usedIn.map((product) {
        final component = product.components.firstWhere(
          (c) => c.materialId == materialId,
        );
        return ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.precision_manufacturing_outlined),
          title: Text(product.name),
          subtitle: Text(
            'Расход ${fmt(component.quantity)} ${component.unit} на изделие'
            '${product.article.isEmpty ? '' : ' • Арт. ${product.article}'}',
          ),
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: () {
            final nav = Navigator.of(context);
            nav.pop();
            nav.push(
              MaterialPageRoute(
                builder: (_) => ProductDetailScreen(productId: product.id),
              ),
            );
          },
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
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
                widget.item == null
                    ? 'Новый материал'
                    : 'Редактирование материала',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _name,
                autofocus: widget.item == null,
                decoration: const InputDecoration(labelText: 'Наименование'),
                validator: (value) => (value ?? '').trim().isEmpty
                    ? 'Введите наименование'
                    : null,
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _unit,
                decoration: const InputDecoration(
                  labelText: 'Единица измерения',
                ),
                items: units
                    .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                    .toList(),
                onChanged: (value) =>
                    setState(() => _unit = value ?? units.first),
              ),
              const SizedBox(height: 14),
              _categoryDropdown(store),
              const SizedBox(height: 14),
              NumberField(
                controller: _stock,
                label: 'Текущий остаток',
                suffix: _unit,
              ),
              const SizedBox(height: 14),
              NumberField(
                controller: _price,
                label: 'Цена за единицу',
                suffix: '₽',
              ),
              const SizedBox(height: 14),
              NumberField(
                controller: _threshold,
                label: 'Минимальный порог остатка',
                suffix: _unit,
                helperText: 'При остатке ниже или равном порогу будет тревога',
              ),
              if (widget.item != null) ...[
                const SizedBox(height: 20),
                const SectionTitle('Используется в готовых изделиях'),
                const SizedBox(height: 8),
                _usedInProducts(store),
              ],
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: () => _save(store),
                icon: const Icon(Icons.save_outlined),
                label: Text(
                  widget.item == null
                      ? 'Добавить материал'
                      : 'Сохранить изменения',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<MaterialItem?> showMaterialEditor(
  BuildContext context,
  MaterialItem? item,
) {
  return showModalBottomSheet<MaterialItem?>(
    context: context,
    isScrollControlled: true,
    builder: (_) => MaterialEditorSheet(item: item),
  );
}
