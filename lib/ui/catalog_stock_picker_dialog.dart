import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../services/photo_service.dart';
import '../theme.dart';
import '../utils.dart';
import 'widgets.dart';

/// Результат выбора позиций со склада для папки каталога.
class CatalogStockPickerResult {
  final List<String> productIds;
  final List<String> materialIds;
  final bool createManually;

  const CatalogStockPickerResult({
    this.productIds = const [],
    this.materialIds = const [],
    this.createManually = false,
  });
}

/// Открывает окно выбора существующих позиций со склада для папки каталога.
Future<CatalogStockPickerResult?> showCatalogStockPicker({
  required BuildContext context,
  required String categoryId,
}) {
  return showDialog<CatalogStockPickerResult>(
    context: context,
    builder: (_) => CatalogStockPickerDialog(categoryId: categoryId),
  );
}

enum _StockSection { all, finished, materials }

class _Entry {
  final String key; // 'p:<id>' или 'm:<id>'
  final bool isMaterial;
  final String id;
  final String name;
  final String article;
  final double stock;
  final String unit;
  final List<String> photos;
  final String photoFolder;
  final bool alreadyAdded;

  const _Entry({
    required this.key,
    required this.isMaterial,
    required this.id,
    required this.name,
    required this.article,
    required this.stock,
    required this.unit,
    required this.photos,
    required this.photoFolder,
    required this.alreadyAdded,
  });
}

/// Выбор существующих позиций из раздела «Склад» (изделия и материалы)
/// для привязки к текущей папке каталога. Дубликаты не создаются.
class CatalogStockPickerDialog extends StatefulWidget {
  final String categoryId;

  const CatalogStockPickerDialog({super.key, required this.categoryId});

  @override
  State<CatalogStockPickerDialog> createState() =>
      _CatalogStockPickerDialogState();
}

class _CatalogStockPickerDialogState extends State<CatalogStockPickerDialog> {
  final _search = TextEditingController();
  _StockSection _section = _StockSection.all;
  final Set<String> _selected = {};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<_Entry> _entries(AppStore store) {
    final folderId = widget.categoryId;
    final query = _search.text.trim().toLowerCase().replaceAll('#', '');
    final result = <_Entry>[];

    if (_section != _StockSection.materials) {
      for (final p in store.products) {
        final matches =
            query.isEmpty ||
            p.name.toLowerCase().contains(query) ||
            p.article.toLowerCase().contains(query);
        if (!matches) continue;
        result.add(
          _Entry(
            key: 'p:${p.id}',
            isMaterial: false,
            id: p.id,
            name: p.name,
            article: p.article,
            stock: p.stock,
            unit: 'шт',
            photos: p.photos,
            photoFolder: PhotoService.photosDirName,
            alreadyAdded:
                p.categoryId == folderId ||
                p.compatibleCategoryIds.contains(folderId),
          ),
        );
      }
    }

    if (_section != _StockSection.finished) {
      for (final m in store.materials) {
        final matches = query.isEmpty || m.name.toLowerCase().contains(query);
        if (!matches) continue;
        result.add(
          _Entry(
            key: 'm:${m.id}',
            isMaterial: true,
            id: m.id,
            name: m.name,
            article: '',
            stock: m.stock,
            unit: m.unit,
            photos: m.photos,
            photoFolder: PhotoService.materialPhotosDirName,
            alreadyAdded: store.isMaterialInCategory(m.id, folderId),
          ),
        );
      }
    }

    return result;
  }

  void _toggle(_Entry entry) {
    if (entry.alreadyAdded) return;
    setState(() {
      if (_selected.contains(entry.key)) {
        _selected.remove(entry.key);
      } else {
        _selected.add(entry.key);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final themeKind = AppThemeKind
        .values[store.settings.themeIndex % AppThemeKind.values.length];
    final scheme = Theme.of(context).colorScheme;
    final entries = _entries(store);
    final selectedProducts = <String>[];
    final selectedMaterials = <String>[];
    for (final key in _selected) {
      if (key.startsWith('p:')) {
        selectedProducts.add(key.substring(2));
      } else if (key.startsWith('m:')) {
        selectedMaterials.add(key.substring(2));
      }
    }
    final canAdd = selectedProducts.isNotEmpty || selectedMaterials.isNotEmpty;

    return AlertDialog(
      backgroundColor: AppThemeCard.color(themeKind),
      title: const Text('Добавить изделия из склада'),
      contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Поиск по названию или артикулу...',
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                _filterChip('Все', _StockSection.all),
                _filterChip('Готовый запас', _StockSection.finished),
                _filterChip('Склад материалов', _StockSection.materials),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 380,
              child: entries.isEmpty
                  ? Center(
                      child: Text(
                        'Ничего не найдено',
                        style: TextStyle(
                          color: scheme.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: entries.length,
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        color: scheme.outline.withValues(alpha: 0.15),
                      ),
                      itemBuilder: (context, index) =>
                          _entryTile(entries[index], scheme),
                    ),
            ),
            const Divider(height: 1),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => Navigator.pop(
                  context,
                  const CatalogStockPickerResult(createManually: true),
                ),
                icon: const Icon(Icons.add_circle_outline),
                label: const Text('Создать новое изделие вручную'),
              ),
            ),
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: canAdd
              ? () => Navigator.pop(
                  context,
                  CatalogStockPickerResult(
                    productIds: selectedProducts,
                    materialIds: selectedMaterials,
                  ),
                )
              : null,
          child: const Text('Добавить выбранные в папку'),
        ),
      ],
    );
  }

  Widget _filterChip(String label, _StockSection value) {
    final selected = _section == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _section = value),
    );
  }

  Widget _entryTile(_Entry entry, ColorScheme scheme) {
    final checked = _selected.contains(entry.key);
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Checkbox(
            value: entry.alreadyAdded || checked,
            onChanged: entry.alreadyAdded ? null : (_) => _toggle(entry),
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 48,
              height: 48,
              child: entry.photos.isEmpty
                  ? Container(
                      color: scheme.surfaceContainerHighest,
                      child: Icon(
                        entry.isMaterial
                            ? Icons.inventory_2_outlined
                            : Icons.directions_car_outlined,
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38),
                        size: 24,
                      ),
                    )
                  : StoredImage(
                      fileName: entry.photos.first,
                      folder: entry.photoFolder,
                    ),
            ),
          ),
          const SizedBox(width: 10),
        ],
      ),
      title: Text(
        entry.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        [
          if (entry.article.isNotEmpty) 'Арт. ${entry.article}',
          'Остаток: ${fmt(entry.stock)} ${entry.unit}',
        ].join(' • '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12,
          color: scheme.onSurface.withValues(alpha: 0.65),
        ),
      ),
      trailing: entry.alreadyAdded
          ? Text(
              'Добавлено',
              style: TextStyle(
                fontSize: 11,
                color: scheme.primary,
                fontWeight: FontWeight.w600,
              ),
            )
          : null,
      onTap: entry.alreadyAdded ? null : () => _toggle(entry),
    );
  }
}
