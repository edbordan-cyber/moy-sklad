import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../models/product.dart';
import '../models/product_category.dart';
import '../services/photo_service.dart';
import '../theme.dart';
import '../utils.dart';
import 'photo_carousel.dart';
import 'product_helpers.dart';
import 'widgets.dart';

/// Карточка создания/редактирования изделия: фото, калькуляция, цена.
class ProductEditorScreen extends StatefulWidget {
  final Product? product;

  /// Папка для нового изделия (из каталога при создании внутри папки).
  final String? initialCategoryId;

  const ProductEditorScreen({super.key, this.product, this.initialCategoryId});

  @override
  State<ProductEditorScreen> createState() => _ProductEditorScreenState();
}

class _ProductEditorScreenState extends State<ProductEditorScreen> {
  static const maxPhotos = 10;
  static const maxComponents = 10;

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _article = TextEditingController();
  final _description = TextEditingController();
  final _regularPrice = TextEditingController();
  final _wholesalePrice = TextEditingController();
  final _compatTags = TextEditingController();
  final List<TextEditingController> _quantities = [];
  final Set<String> _newPhotos = {};
  String? _selectedCategoryId;

  late Product _draft;
  bool _saved = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final original = widget.product;
    _draft =
        original ?? Product.create(name: '', description: '', salePrice: 0);
    _name.text = _draft.name;
    _article.text = _draft.article;
    _description.text = _draft.description;
    _regularPrice.text = original == null
        ? ''
        : fmt(_draft.regularPrice ?? _draft.salePrice);
    _wholesalePrice.text = _draft.wholesalePrice == null
        ? ''
        : fmt(_draft.wholesalePrice!);
    _compatTags.text = _draft.compatibilityTags;
    _selectedCategoryId = _draft.categoryId ?? widget.initialCategoryId;
    _syncControllers();
  }

  @override
  void dispose() {
    _name.dispose();
    _article.dispose();
    _description.dispose();
    _regularPrice.dispose();
    _wholesalePrice.dispose();
    _compatTags.dispose();
    for (final controller in _quantities) {
      controller.dispose();
    }
    super.dispose();
  }

  void _syncControllers() {
    while (_quantities.length < _draft.components.length) {
      _quantities.add(TextEditingController());
    }
    while (_quantities.length > _draft.components.length) {
      _quantities.removeLast().dispose();
    }
    for (var i = 0; i < _draft.components.length; i++) {
      if (_quantities[i].text.isEmpty) {
        _quantities[i].text = fmt(_draft.components[i].quantity);
      }
    }
  }

  List<ProductComponent> _componentsWithFields() {
    final result = <ProductComponent>[];
    for (var i = 0; i < _draft.components.length; i++) {
      final component = _draft.components[i];
      final quantity = parseDouble(_quantities[i].text) ?? component.quantity;
      result.add(component.copyWith(quantity: quantity));
    }
    return result;
  }

  double _cost(AppStore store) {
    var total = 0.0;
    for (final component in _componentsWithFields()) {
      final price =
          store.materialById(component.materialId)?.price ?? component.price;
      total += component.quantity * price;
    }
    return total;
  }

  List<Shortage> _shortages(AppStore store) {
    final temporary = _draft.copyWith(components: _componentsWithFields());
    return findShortages(temporary, store);
  }

  Future<void> _addPhotos(ImageSource source) async {
    final remaining = maxPhotos - _draft.photos.length;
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
        final name = await PhotoService.instance.copyImage(file);
        names.add(name);
        _newPhotos.add(name);
      }
      if (names.isEmpty) return;
      if (!mounted) return;
      setState(
        () => _draft = _draft.copyWith(photos: [..._draft.photos, ...names]),
      );
    } catch (e) {
      _message('Не удалось добавить фото: $e');
    }
  }

  Future<void> _removePhoto(int index) async {
    final name = _draft.photos[index];
    if (_newPhotos.contains(name)) {
      await PhotoService.instance.deletePhoto(name);
      _newPhotos.remove(name);
    }
    if (!mounted) return;
    final photos = List<String>.from(_draft.photos)..removeAt(index);
    setState(() => _draft = _draft.copyWith(photos: photos));
  }

  void _addComponent(AppStore store) {
    if (_draft.components.length >= maxComponents) {
      _message('Можно добавить не более $maxComponents компонентов');
      return;
    }
    if (store.materials.isEmpty) {
      _message('Сначала добавьте материалы на общем складе');
      return;
    }
    setState(() {
      _draft = _draft.copyWith(
        components: [
          ..._draft.components,
          ProductComponent.create(material: store.materials.first, quantity: 1),
        ],
      );
    });
    _syncControllers();
  }

  void _removeComponent(int index) {
    setState(() {
      final components = List<ProductComponent>.from(_draft.components)
        ..removeAt(index);
      _draft = _draft.copyWith(components: components);
    });
    _syncControllers();
  }

  void _changeMaterial(int index, String materialId, AppStore store) {
    final material = store.materialById(materialId);
    if (material == null) return;
    final quantity = parseDouble(_quantities[index].text) ?? 1;
    setState(() {
      final components = List<ProductComponent>.from(_draft.components);
      components[index] = ProductComponent.create(
        material: material,
        quantity: quantity,
      );
      _draft = _draft.copyWith(components: components);
    });
    _syncControllers();
  }

  Future<void> _save(AppStore store) async {
    if (!_formKey.currentState!.validate()) return;
    final components = _componentsWithFields().map((component) {
      final material = store.materialById(component.materialId);
      if (material == null) return component;
      return ProductComponent(
        id: component.id,
        materialId: material.id,
        materialName: material.name,
        unit: material.unit,
        quantity: component.quantity,
        price: material.price,
      );
    }).toList();

    final regular = parseDouble(_regularPrice.text);
    final wholesale = parseDouble(_wholesalePrice.text);
    final saved = _draft.copyWith(
      name: _name.text,
      article: _article.text,
      description: _description.text,
      salePrice: regular ?? _draft.salePrice,
      regularPrice: regular,
      clearRegularPrice: regular == null,
      wholesalePrice: wholesale,
      clearWholesalePrice: wholesale == null,
      compatibilityTags: _compatTags.text,
      photos: _draft.photos,
      components: components,
      categoryId: _selectedCategoryId,
    );

    setState(() => _busy = true);
    try {
      await store.saveProduct(saved);
      _saved = true;
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _message('Не удалось сохранить: $e');
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _onPop(bool didPop, Object? result) async {
    if (didPop) return;
    if (!_saved) {
      for (final name in _newPhotos) {
        await PhotoService.instance.deletePhoto(name);
      }
    }
    if (mounted) Navigator.pop(context, _saved);
  }

  /// Выбор родительской папки через дерево категорий (любая глубина).
  Widget _categoryPicker(AppStore store) {
    final selected = _selectedCategoryId == null
        ? null
        : store.productCategoryById(_selectedCategoryId!);
    final path = selected == null
        ? 'Без папки (корень каталога)'
        : store.productCategoryPath(selected).map((c) => c.name).join(' › ');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.folder_open_outlined),
      title: const Text('Папка каталога'),
      subtitle: Text(path, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: const Icon(Icons.arrow_forward_ios, size: 16),
      onTap: () async {
        String? picked = _selectedCategoryId;
        var confirmed = false;
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => StatefulBuilder(
            builder: (ctx, setDlg) => AlertDialog(
              title: const Text('Выберите папку'),
              content: SizedBox(
                width: double.maxFinite,
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    RadioListTile<String?>(
                      title: const Text('Без папки (корень каталога)'),
                      value: null,
                      groupValue: picked,
                      onChanged: (v) => setDlg(() => picked = v),
                    ),
                    ...store.productCategoriesTreeOrder().map(
                      (c) => RadioListTile<String?>(
                        title: Text(
                          '${'  ' * store.productCategoryDepth(c)}${c.name}',
                        ),
                        value: c.id,
                        groupValue: picked,
                        onChanged: (v) => setDlg(() => picked = v),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Отмена'),
                ),
                FilledButton(
                  onPressed: () {
                    confirmed = true;
                    Navigator.pop(dialogContext);
                  },
                  child: const Text('Выбрать'),
                ),
              ],
            ),
          ),
        );
        if (!confirmed || !mounted) return;
        setState(() => _selectedCategoryId = picked);
      },
    );
  }

  /// Окно выбора связанных изделий (двигателей или совместимых деталей).
  Future<void> _selectLinks(AppStore store, {required bool engines}) async {
    final all = store.products.where((p) => p.id != _draft.id).toList();
    if (all.isEmpty) {
      _message('Сначала добавьте другие изделия в каталог');
      return;
    }
    final selected = <String>{
      ...(engines ? _draft.engineIds : _draft.compatibleProductIds),
    };
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(engines ? 'Выберите двигатели' : 'Выберите совместимые детали'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: all.map((p) {
                return CheckboxListTile(
                  title: Text(p.name),
                  subtitle: p.article.isEmpty ? null : Text('Арт. ${p.article}'),
                  value: selected.contains(p.id),
                  onChanged: (checked) => setDlg(() {
                    if (checked == true) {
                      selected.add(p.id);
                    } else {
                      selected.remove(p.id);
                    }
                  }),
                );
              }).toList(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Выбрать'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _draft = _draft.copyWith(
        engineIds: engines ? selected.toList() : const [],
        compatibleProductIds: engines ? const [] : selected.toList(),
      );
    });
  }

  Future<void> _editLinks(AppStore store, {required bool engines}) =>
      _selectLinks(store, engines: engines);

  Widget _linkTile(
    AppStore store, {
    required bool engines,
  }) {
    final ids = engines ? _draft.engineIds : _draft.compatibleProductIds;
    final subtitle = ids.isEmpty
        ? 'Не выбрано'
        : ids
            .map((id) => store.productById(id)?.name ?? 'Изделие')
            .join(', ');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        engines ? Icons.engineering_outlined : Icons.build_outlined,
      ),
      title: Text(engines ? 'Двигатели' : 'Совместимые детали'),
      subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: const Icon(Icons.arrow_forward_ios, size: 16),
      onTap: () => _editLinks(store, engines: engines),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _onPop,
      child: Consumer<AppStore>(
        builder: (context, store, _) {
          final cost = _cost(store);
          final sale = parseDouble(_regularPrice.text) ?? 0;
          final profit = sale - cost;
          final shortages = _shortages(store);
          final themeKind = AppThemeKind
              .values[store.settings.themeIndex % AppThemeKind.values.length];

          return Scaffold(
            appBar: AppBar(
              title: Text(
                widget.product == null
                    ? 'Новое изделие'
                    : 'Редактирование изделия',
              ),
            ),
            body: Form(
              key: _formKey,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _name,
                      decoration: const InputDecoration(
                        labelText: 'Название модели',
                      ),
                      validator: (value) => (value ?? '').trim().isEmpty
                          ? 'Введите название'
                          : null,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _article,
                      decoration: const InputDecoration(
                        labelText: 'Артикул',
                        hintText: 'Код детали для поиска',
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _description,
                      maxLines: 3,
                      decoration: const InputDecoration(labelText: 'Описание'),
                    ),
                    const SizedBox(height: 14),
                    _categoryPicker(store),
                    const Divider(height: 1),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: NumberField(
                            controller: _regularPrice,
                            label: 'Цена обычная',
                            suffix: '₽',
                            allowEmpty: true,
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: NumberField(
                            controller: _wholesalePrice,
                            label: 'Цена оптовая',
                            suffix: '₽',
                            allowEmpty: true,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _compatTags,
                      decoration: const InputDecoration(
                        labelText: 'Теги совместимости',
                        hintText: 'Например: Audi, Q7, 4M',
                        helperText: 'Через запятую; при включённом автозаполнении '
                            'добавляются теги связанных элементов',
                      ),
                    ),
                    const SizedBox(height: 20),
                    const SectionTitle('Совместимость'),
                    const SizedBox(height: 4),
                    _linkTile(store, engines: true),
                    _linkTile(store, engines: false),
                    const SizedBox(height: 24),
                    const SectionTitle('Фотографии (до 10)'),
                    const SizedBox(height: 10),
                    PhotoCarousel(
                      photos: _draft.photos,
                      onRemove: _removePhoto,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _addPhotos(ImageSource.gallery),
                            icon: const Icon(Icons.photo_library_outlined),
                            label: const Text('Галерея'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _addPhotos(ImageSource.camera),
                            icon: const Icon(Icons.photo_camera_outlined),
                            label: const Text('Камера'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        const Expanded(
                          child: SectionTitle('Компоненты (до 10)'),
                        ),
                        IconButton(
                          onPressed: () => _addComponent(store),
                          tooltip: 'Добавить компонент',
                          icon: const Icon(Icons.add_circle_outline),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (_draft.components.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'Компоненты не добавлены. Нажмите «+», чтобы выбрать материал со склада.',
                          style: TextStyle(color: Colors.white60),
                        ),
                      ),
                    ...List.generate(_draft.components.length, (index) {
                      final component = _draft.components[index];
                      final material = store.materialById(component.materialId);
                      final price = material?.price ?? component.price;
                      final quantity =
                          parseDouble(_quantities[index].text) ??
                          component.quantity;
                      final short =
                          material != null && quantity > material.stock;
                      return Card(
                        color: short
                            ? const Color(0xFF3A171B)
                            : AppThemeCard.color(themeKind),
                        margin: const EdgeInsets.only(bottom: 10),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: DropdownButtonFormField<String>(
                                      key: ValueKey(
                                        'component_${component.id}',
                                      ),
                                      initialValue: component.materialId,
                                      isExpanded: true,
                                      decoration: const InputDecoration(
                                        labelText: 'Материал',
                                      ),
                                      items: store.materials.map((
                                        materialItem,
                                      ) {
                                        return DropdownMenuItem<String>(
                                          value: materialItem.id,
                                          child: Text(
                                            '${materialItem.name} (${fmt(materialItem.stock)} ${materialItem.unit})',
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        );
                                      }).toList(),
                                      onChanged: (value) {
                                        if (value != null)
                                          _changeMaterial(index, value, store);
                                      },
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: () => _removeComponent(index),
                                    tooltip: 'Убрать компонент',
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      color: Colors.redAccent,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              NumberField(
                                controller: _quantities[index],
                                label: 'Расход на 1 изделие',
                                suffix: material?.unit ?? component.unit,
                                onChanged: (_) => setState(() {}),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Цена: ${money(price)}  •  Сумма: ${money(quantity * price)}',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 13,
                                ),
                              ),
                              if (short)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    'Нехватка: нужно ${fmt(quantity)} ${material!.unit}, '
                                    'на складе ${fmt(material.stock)} ${material.unit} '
                                    '(не хватает ${fmt(quantity - material.stock)})',
                                    style: const TextStyle(
                                      color: Colors.redAccent,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    }),
                    FilledButton.icon(
                      onPressed: () => _addComponent(store),
                      icon: const Icon(Icons.add),
                      label: const Text('Добавить компонент'),
                    ),
                    if (shortages.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF421A1E),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Внимание! Нехватка материалов:\n'
                          '${shortages.map((s) => '• ${s.materialName}: нужно ${fmt(s.needed)} ${s.unit}, есть ${fmt(s.available)} ${s.unit}').join('\n')}',
                          style: const TextStyle(color: Colors.redAccent),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    const SectionTitle('Автоматический расчёт'),
                    const SizedBox(height: 10),
                    Card(
                      color: AppThemeCard.color(themeKind),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            _CalcRow(
                              label: 'Себестоимость',
                              value: money(cost),
                            ),
                            _CalcRow(
                              label: 'Цена обычная',
                              value: money(sale),
                            ),
                            const Divider(),
                            _CalcRow(
                              label: 'Чистая прибыль',
                              value: money(profit),
                              valueColor: profit >= 0
                                  ? Colors.greenAccent
                                  : Colors.redAccent,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: _busy ? null : () => _save(store),
                      icon: _busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save_outlined),
                      label: const Text('Сохранить изделие'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CalcRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _CalcRow({required this.label, required this.value, this.valueColor});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: Colors.white70)),
        Text(
          value,
          style: TextStyle(
            color: valueColor ?? Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 16,
          ),
        ),
      ],
    ),
  );
}
