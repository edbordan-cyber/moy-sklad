import '../utils.dart';

/// Статус оплаты позиции: unpaid / partial / paid.
const String kPayUnpaid = 'unpaid';
const String kPayPartial = 'partial';
const String kPayPaid = 'paid';

/// Статус наличия позиции: in_stock / in_production / waiting.
const String kAvailInStock = 'in_stock';
const String kAvailInProduction = 'in_production';
const String kAvailWaiting = 'waiting';

/// Позиция раздела «Готово к отгрузке» (Ready for shipment).
/// Не списывает материалы со склада — это только учёт заказов клиентов.
class OrderItem {
  final String id;

  /// Название позиции (из каталога/склада или введено вручную).
  final String name;

  /// Ссылка на изделие из каталога (если выбрано из каталога).
  final String? productId;

  /// Ссылка на материал со склада (если выбрано со склада).
  final String? materialId;
  final int quantity;
  final String note;

  /// Статус оплаты: [kPayUnpaid] / [kPayPartial] / [kPayPaid].
  final String payStatus;

  /// Статус наличия: [kAvailInStock] / [kAvailInProduction] / [kAvailWaiting].
  final String availStatus;

  /// Порядок позиции в разделе «Готово к отгрузке» (сортировка пользователем).
  /// Чем больше значение, тем ниже позиция в списке.
  final int sortOrder;

  /// true = «Готово к отгрузке». Поле сохранено для совместимости данных;
  /// раздел «В заказе» удалён, все позиции относятся к отгрузке.
  final bool isShipping;
  final DateTime createdAt;

  const OrderItem({
    required this.id,
    required this.name,
    this.productId,
    this.materialId,
    required this.quantity,
    required this.note,
    required this.payStatus,
    required this.availStatus,
    required this.sortOrder,
    required this.isShipping,
    required this.createdAt,
  });

  /// Совместимость со старым API: полностью оплачено.
  bool get isPaid => payStatus == kPayPaid;

  factory OrderItem.create({
    required String name,
    String? productId,
    String? materialId,
    required int quantity,
    required String note,
    required bool isShipping,
    String payStatus = kPayUnpaid,
    String availStatus = kAvailInStock,
    int sortOrder = 0,
  }) {
    return OrderItem(
      id: newId(),
      name: name.trim(),
      productId: productId,
      materialId: materialId,
      quantity: quantity,
      note: note.trim(),
      payStatus: payStatus,
      availStatus: availStatus,
      sortOrder: sortOrder,
      isShipping: isShipping,
      createdAt: DateTime.now(),
    );
  }

  OrderItem copyWith({
    String? name,
    String? productId,
    String? materialId,
    int? quantity,
    String? note,
    String? payStatus,
    String? availStatus,
    int? sortOrder,
    bool? isPaid,
    bool? isShipping,
  }) => OrderItem(
    id: id,
    name: name ?? this.name,
    productId: productId ?? this.productId,
    materialId: materialId ?? this.materialId,
    quantity: quantity ?? this.quantity,
    note: note ?? this.note,
    payStatus: isPaid == null
        ? (payStatus ?? this.payStatus)
        : (isPaid ? kPayPaid : kPayUnpaid),
    availStatus: availStatus ?? this.availStatus,
    sortOrder: sortOrder ?? this.sortOrder,
    isShipping: isShipping ?? this.isShipping,
    createdAt: createdAt,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'product_id': productId,
    'material_id': materialId,
    'quantity': quantity,
    'note': note,
    'is_paid': isPaid ? 1 : 0,
    'is_shipping': isShipping ? 1 : 0,
    'pay_status': payStatus,
    'avail_status': availStatus,
    'sort_order': sortOrder,
    'created_at': createdAt.millisecondsSinceEpoch,
  };

  factory OrderItem.fromMap(Map<String, Object?> m) {
    final legacyPaid = (m['is_paid'] as num?)?.toInt() == 1;
    final payStatus =
        (m['pay_status'] as String?) ?? (legacyPaid ? kPayPaid : kPayUnpaid);
    return OrderItem(
      id: m['id'] as String,
      name: m['name'] as String,
      productId: m['product_id'] as String?,
      materialId: m['material_id'] as String?,
      quantity: (m['quantity'] as num?)?.toInt() ?? 1,
      note: m['note'] as String? ?? '',
      payStatus: payStatus,
      availStatus: (m['avail_status'] as String?) ?? kAvailInStock,
      sortOrder: (m['sort_order'] as num?)?.toInt() ?? 0,
      isShipping: true,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (m['created_at'] as num?)?.toInt() ?? 0,
      ),
    );
  }
}
