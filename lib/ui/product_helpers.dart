import '../data/app_store.dart';
import '../models/product.dart';

class Shortage {
  final String materialName;
  final double needed;
  final double available;
  final String unit;

  const Shortage({
    required this.materialName,
    required this.needed,
    required this.available,
    required this.unit,
  });
}

/// Компоненты, расход которых превышает текущий остаток на складе.
List<Shortage> findShortages(
  Product product,
  AppStore store, {
  int quantity = 1,
}) {
  final neededByMaterial = <String, double>{};
  for (final component in product.components) {
    neededByMaterial[component.materialId] =
        (neededByMaterial[component.materialId] ?? 0) +
        component.quantity * quantity;
  }

  final result = <Shortage>[];
  for (final entry in neededByMaterial.entries) {
    final material = store.materialById(entry.key);
    if (material == null) continue;
    if (entry.value > material.stock) {
      result.add(
        Shortage(
          materialName: material.name,
          needed: entry.value,
          available: material.stock,
          unit: material.unit,
        ),
      );
    }
  }
  return result;
}
