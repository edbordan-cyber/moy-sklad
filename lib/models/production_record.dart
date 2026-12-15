import '../utils.dart';

/// Строка фактического расхода материала при производстве.
class ConsumptionItem {
  final String id;
  final String materialId;
  final String materialName;
  final double quantity;
  final String unit;
  final double price;
  final double amount;

  const ConsumptionItem({
    required this.id,
    required this.materialId,
    required this.materialName,
    required this.quantity,
    required this.unit,
    required this.price,
    required this.amount,
  });

  Map<String, Object?> toMap({required String recordId}) => {
        'id': id,
        'record_id': recordId,
        'material_id': materialId,
        'material_name': materialName,
        'quantity': quantity,
        'unit': unit,
        'price': price,
        'amount': amount,
      };

  factory ConsumptionItem.fromMap(Map<String, Object?> m) => ConsumptionItem(
        id: m['id'] as String,
        materialId: (m['material_id'] as String?) ?? '',
        materialName: (m['material_name'] as String?) ?? '',
        quantity: (m['quantity'] as num?)?.toDouble() ?? 0,
        unit: (m['unit'] as String?) ?? '',
        price: (m['price'] as num?)?.toDouble() ?? 0,
        amount: (m['amount'] as num?)?.toDouble() ?? 0,
      );
}

/// Факт производства (и списания материалов со склада).
class ProductionRecord {
  final String id;
  final String productId;
  final String productName;
  final int quantity;
  final double cost;
  final double salePrice;
  final double profit;
  final DateTime createdAt;
  final List<ConsumptionItem> items;

  const ProductionRecord({
    required this.id,
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.cost,
    required this.salePrice,
    required this.profit,
    required this.createdAt,
    required this.items,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'product_id': productId,
        'product_name': productName,
        'quantity': quantity,
        'cost': cost,
        'sale_price': salePrice,
        'profit': profit,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory ProductionRecord.fromMap(Map<String, Object?> m, List<ConsumptionItem> items) =>
      ProductionRecord(
        id: m['id'] as String,
        productId: (m['product_id'] as String?) ?? '',
        productName: (m['product_name'] as String?) ?? '',
        quantity: (m['quantity'] as num?)?.toInt() ?? 1,
        cost: (m['cost'] as num?)?.toDouble() ?? 0,
        salePrice: (m['sale_price'] as num?)?.toDouble() ?? 0,
        profit: (m['profit'] as num?)?.toDouble() ?? 0,
        createdAt: DateTime.fromMillisecondsSinceEpoch((m['created_at'] as num?)?.toInt() ?? 0),
        items: items,
      );
}

class ProductionResult {
  final ProductionRecord record;
  final List<String> lowStockNames;

  const ProductionResult({required this.record, required this.lowStockNames});
}
