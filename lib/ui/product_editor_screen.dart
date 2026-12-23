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
  static const maxWorkItems = 10;

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _article = TextEditingController();
  final _description = TextEditingController();
  final _regularPrice = TextEditingController();
  final _wholesalePrice = TextEditingController();
  final _minStock = TextEditingController();
  final List<TextEditingController> _quantities = [];
  final List<TextEditingController> _workNames = [];
  final List<TextEditingController> _workAmounts = [];
  final Set<String> _newPhotos = {};
  String? _selectedCategoryId;
  final Set<String> _compatibleCategoryIds = {};
  late List<String> _compatTags;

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
    _minStock.text = _draft.minStock > 0 ? fmt(_draft.minStock) : '';
    _selectedCategoryId = _draft.categoryId ?? widget.initialCategoryId;
    _compatibleCategoryIds.addAll(_draft.compatibleCategoryIds);
    // При создании внутри папки — автоматически добавляем её в совместимость.
    if (widget.product == null && widget.initialCategoryId != null) {
      _compatibleCategoryIds.add(widget.initialCategoryId!);
    }
    _compatTags = parseTags(_draft.compatibilityTags);
    _syncControllers();
  }

  @override
  void dispose() {
    _name.dispose();
    _article.dispose();
    _description.dispose();
    _regularPrice.dispose();
    _wholesalePrice.dispose();
    _minStock.dispose();
    for (final controller in _quantities) {
      controller.dispose();
    }
    for (final controller in _workNames) {
      controller.dispose();
    }
    for (final controller in _workAmounts) {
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

    while (_workNames.length < _draft.workItems.length) {
      _workNames.add(TextEditingController());
      _workAmounts.add(TextEditingController());
    }
    while (_workNames.length > _draft.workItems.length) {
      _workNames.removeLast().dispose();
      _workAmounts.removeLast().dispose();
    }
    for (var i = 0; i < _draft.workItems.length; i++) {
      if (_workNames[i].text.isEmpty) {
        _workNames[i].text = _draft.workItems[i].name;
      }
      if (_workAmounts[i].text.isEmpty) {
        _workAmounts[i].text = fmt(_draft.workItems[i].amount);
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

  List<ProductWorkItem> _workItemsWithFields() {
    final result = <ProductWorkItem>[];
    for (var i = 0; i < _draft.workItems.length; i++) {
      final item = _draft.workItems[i];
      final name = _workNames[i].text;
      final amount = parseDouble(_workAmounts[i].text) ?? item.amount;
      result.add(item.copyWith(name: name, amount: amount));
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
    for (final work in _workItemsWithFields()) {
      total += work.amount;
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

  void _addWorkItem() {
    if (_draft.workItems.length >= maxWorkItems) {
      _message('Можно добавить не более $maxWorkItems пунктов работы/зарплаты');
      return;
    }
    setState(() {
      _draft = _draft.copyWith(
        workItems: [
          ..._draft.workItems,
          ProductWorkItem.create(name: '', amount: 0),
        ],
      );
    });
    _syncControllers();
  }

  void _removeWorkItem(int index) {
    setState(() {
      final workItems = List<ProductWorkItem>.from(_draft.workItems)
        ..removeAt(index);
      _draft = _draft.copyWith(workItems: workItems);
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
      compatibilityTags: _compatTags.join(', '),
      minStock: parseDouble(_minStock.text) ?? 0,
      photos: _draft.photos,
      components: components,
      workItems: _workItemsWithFields(),
      categoryId: _selectedCategoryId,
      compatibleCategoryIds: _compatibleCategoryIds.toList(),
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

  Future<void> _addCompatibility(AppStore store) async {
    final tagController = TextEditingController();
    final picked = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Добавить совместимость'),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: tagController,
                    decoration: const InputDecoration(
                      labelText: 'Произвольный тег / модель',
                      hintText: 'Например: VW Passat B6',
                    ),
                    onSubmitted: (v) {
                      final t = v.trim();
                      if (t.isNotEmpty) Navigator.pop(dialogContext, 'tag:$t');
                    },
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () {
                        final t = tagController.text.trim();
                        if (t.isNotEmpty)
                          Navigator.pop(dialogContext, 'tag:$t');
                      },
                      icon: const Icon(Icons.add),
                      label: const Text('Добавить тег'),
                    ),
                  ),
                  const Divider(),
                  const SizedBox(height: 6),
                  const Text(
                    'Папки каталога:',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  ...store.productCategoriesTreeOrder().map((c) {
                    final selected = _compatibleCategoryIds.contains(c.id);
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        selected ? Icons.check_circle : Icons.folder_outlined,
                        color: selected ? Theme.of(context).colorScheme.success : null,
                        size: 20,
                      ),
                      title: Text(
                        '${'  ' * store.productCategoryDepth(c)}${c.name}',
                      ),
                      onTap: () => Navigator.pop(dialogContext, 'cat:${c.id}'),
                    );
                  }),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Закрыть'),
            ),
          ],
        );
      },
    );
    tagController.dispose();
    if (picked == null || !mounted) return;
    setState(() {
      if (picked.startsWith('cat:')) {
        final id = picked.substring(4);
        if (id.isNotEmpty) _compatibleCategoryIds.add(id);
      } else if (picked.startsWith('tag:')) {
        final t = picked.substring(4).trim();
        if (t.isNotEmpty &&
            !_compatTags.any((e) => e.toLowerCase() == t.toLowerCase())) {
          _compatTags.add(t);
        }
      }
    });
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

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _onPop,
      child: Consumer<AppStore>(
        builder: (context, store, _) {
          final materialsCost = _componentsWithFields().fold(
            0.0,
            (sum, c) =>
                sum +
                c.quantity *
                    (store.materialById(c.materialId)?.price ?? c.price),
          );
          final workCost = _workItemsWithFields().fold(
            0.0,
            (sum, w) => sum + w.amount,
          );
          final cost = materialsCost + workCost;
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
                      children: [
                        const Expanded(child: SectionTitle('Совместимость')),
                        TextButton.icon(
                          onPressed: () => _addCompatibility(store),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Добавить папку / модель'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Изделие будет отображаться в выбранных папках как одна карточка (общий остаток, артикул и цены). Можно добавить и произвольный текстовый тег.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurface
                            .withValues(alpha: 0.6),
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (_compatibleCategoryIds.isEmpty && _compatTags.isEmpty)
                      Text(
                        'Не выбрано. Нажмите «Добавить папку / модель».',
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurface
                              .withValues(alpha: 0.55),
                        ),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ..._compatibleCategoryIds.map((id) {
                            final name =
                                store.productCategoryById(id)?.name ?? 'Папка';
                            return InputChip(
                              avatar: const Icon(
                                Icons.folder_outlined,
                                size: 18,
                              ),
                              label: Text(name),
                              onDeleted: () => setState(
                                () => _compatibleCategoryIds.remove(id),
                              ),
                            );
                          }),
                          ..._compatTags.map((tag) {
                            return InputChip(
                              avatar: const Icon(Icons.sell_outlined, size: 18),
                              label: Text(tag),
                              onDeleted: () =>
                                  setState(() => _compatTags.remove(tag)),
                            );
                          }),
                        ],
                      ),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: NumberField(
                            controller: _regularPrice,
                            label: 'Обычная цена',
                            suffix: '₽',
                            allowEmpty: true,
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: NumberField(
                            controller: _wholesalePrice,
                            label: 'Оптовая цена',
                            suffix: '₽',
                            allowEmpty: true,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    NumberField(
                      controller: _minStock,
                      label: 'Минимальный запас готовых, шт',
                      suffix: 'шт',
                      allowEmpty: true,
                      helperText: 'При остатке не выше порога позиция подсветится на складе',
                    ),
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
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'Компоненты не добавлены. Нажмите «+», чтобы выбрать материал со склада.',
                          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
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
                            ? Theme.of(context).colorScheme.errorContainer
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
                                    icon: Icon(
                                      Icons.delete_outline,
                                      color: Theme.of(context).colorScheme.danger,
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
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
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
                                    style: TextStyle(
                                      color: Theme.of(context).colorScheme.danger,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    }),
                    Row(
                      children: [
                        const Expanded(
                          child: SectionTitle('Работа / Зарплата (до 10)'),
                        ),
                        IconButton(
                          onPressed: _addWorkItem,
                          tooltip: 'Добавить пункт работы/зарплаты',
                          icon: const Icon(Icons.add_circle_outline),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (_draft.workItems.isEmpty)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'Работы и выплаты не добавлены. Нажмите «+», чтобы добавить пункт.',
                          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                        ),
                      ),
                    ...List.generate(_draft.workItems.length, (index) {
                      final work = _draft.workItems[index];
                      return Card(
                        color: AppThemeCard.color(themeKind),
                        margin: const EdgeInsets.only(bottom: 10),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      controller: _workNames[index],
                                      decoration: const InputDecoration(
                                        labelText: 'Наименование / Сотрудник',
                                        hintText: 'Напр. Вова, Эдик, Сварка',
                                      ),
                                      onChanged: (_) => setState(() {}),
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: () => _removeWorkItem(index),
                                    tooltip: 'Убрать пункт',
                                    icon: Icon(
                                      Icons.delete_outline,
                                      color: Theme.of(context).colorScheme.danger,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: NumberField(
                                      controller: _workAmounts[index],
                                      label: 'Сумма за 1 изделие (₽)',
                                      suffix: '₽',
                                      allowEmpty: true,
                                      onChanged: (_) => setState(() {}),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Сумма: ${money(work.amount)}',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                                  fontSize: 13,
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
                          color: Theme.of(context).colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Внимание! Нехватка материалов:\n'
                          '${shortages.map((s) => '• ${s.materialName}: нужно ${fmt(s.needed)} ${s.unit}, есть ${fmt(s.available)} ${s.unit}').join('\n')}',
                          style: TextStyle(color: Theme.of(context).colorScheme.danger),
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
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _CalcRow(
                              label: 'Материалы',
                              value: money(materialsCost),
                            ),
                            _CalcRow(
                              label: 'Работа / Зарплата',
                              value: money(workCost),
                            ),
                            const Divider(),
                            _CalcRow(
                              label: 'Себестоимость',
                              value: money(cost),
                            ),
                            _CalcRow(label: 'Цена обычная', value: money(sale)),
                            const Divider(),
                            _CalcRow(
                              label: 'Чистая прибыль',
                              value: money(profit),
                              valueColor: profit >= 0
                                  ? Theme.of(context).colorScheme.success
                                  : Theme.of(context).colorScheme.danger,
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
        Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        Text(
          value,
          style: TextStyle(
            color: valueColor ?? Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.w700,
            fontSize: 16,
          ),
        ),
      ],
    ),
  );
}
