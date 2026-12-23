import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../models/material_item.dart';
import '../services/photo_service.dart';
import '../utils.dart';
import 'photo_carousel.dart';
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
  late List<String> _photos;
  final Set<String> _newPhotos = {};
  bool _saved = false;
  String? _selectedCategoryId;

  static const units = ['м', 'шт', 'кг'];
  static const maxPhotos = 5;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _name = TextEditingController(text: item?.name ?? '');
    _stock = TextEditingController(text: item == null ? '0' : fmt(item.stock));
    _price = TextEditingController(text: item == null ? '0' : fmt(item.price));
    _threshold = TextEditingController(
      text: item == null ? '0' : fmt(item.minThreshold),
    );
    _unit = item?.unit ?? units.first;
    _selectedCategoryId = item?.categoryId;
    _photos = List<String>.from(item?.photos ?? const []);
  }

  @override
  void dispose() {
    _name.dispose();
    _stock.dispose();
    _price.dispose();
    _threshold.dispose();
    super.dispose();
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// Фото, добавленные в форму, но не сохранённые, не должны оставаться на диске.
  Future<void> _discardNewPhotos() async {
    for (final name in _newPhotos) {
      await PhotoService.instance.deleteMaterialPhoto(name);
    }
    _newPhotos.clear();
  }

  Future<void> _addPhotos(ImageSource source) async {
    final remaining = maxPhotos - _photos.length;
    if (remaining <= 0) {
      _message('Можно прикрепить не более $maxPhotos фотографий');
      return;
    }
    try {
      final picked = source == ImageSource.camera
          ? [await PhotoService.instance.pickFromCamera()]
          : await PhotoService.instance.pickFromGallery();
      final files = picked.whereType<XFile>().take(remaining).toList();
      final names = <String>[];
      for (final file in files) {
        final name = await PhotoService.instance.copyMaterialImage(file);
        names.add(name);
        _newPhotos.add(name);
      }
      if (names.isEmpty || !mounted) return;
      setState(() => _photos = [..._photos, ...names]);
    } catch (e) {
      _message('Не удалось добавить фото: $e');
    }
  }

  Future<void> _removePhoto(int index) async {
    final name = _photos[index];
    if (_newPhotos.remove(name)) {
      await PhotoService.instance.deleteMaterialPhoto(name);
    }
    if (!mounted) return;
    setState(() => _photos = List<String>.from(_photos)..removeAt(index));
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
      photos: _photos,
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
            photos: _photos,
          );
    _saved = true;
    Navigator.pop(context, result);
  }

  /// Блок фотографий материала в том же тёмном стиле, что и формы изделий.
  Widget _photoBlock(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('Фотография материала'),
          const SizedBox(height: 6),
          Text(
            'До $maxPhotos фото. Нажмите на фото для просмотра на весь экран.',
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurface
                  .withValues(alpha: 0.6),
            ),
          ),
          const SizedBox(height: 10),
          PhotoCarousel(
            photos: _photos,
            height: 160,
            folder: PhotoService.materialPhotosDirName,
            onRemove: _removePhoto,
            removeIcon: Icons.close_rounded,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _addPhotos(ImageSource.gallery),
                  icon: Icon(
                    Icons.photo_library_outlined,
                    color: accent,
                    size: 18,
                  ),
                  label: const Text('Галерея'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: accent,
                    side: BorderSide(color: accent.withValues(alpha: 0.6)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _addPhotos(ImageSource.camera),
                  icon: Icon(
                    Icons.photo_camera_outlined,
                    color: accent,
                    size: 18,
                  ),
                  label: const Text('Камера'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: accent,
                    side: BorderSide(color: accent.withValues(alpha: 0.6)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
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
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'Материал пока не используется ни в одном готовом изделии.',
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13),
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
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop && !_saved) await _discardNewPhotos();
      },
      child: Padding(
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
                _photoBlock(context),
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
                  helperText:
                      'При остатке ниже или равном порогу будет тревога',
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
