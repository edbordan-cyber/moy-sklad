import '../utils.dart';

/// Позиция в разделах «В заказе» или «На отправку».
/// Не списывает материалы со склада — это только учёт заказов клиентов.
class OrderItem {
  final String id;

  /// Название позиции (из каталога или введено вручную).
  final String name;

  /// Ссылка на изделие из каталога (если выбрано из каталога).
  final String? productId;
  final int quantity;
  final String note;

  /// Оплачено / Не оплачено.
  final bool isPaid;

  /// true = раздел «На отправку», false = раздел «В заказе».
  final bool isShipping;
  final DateTime createdAt;

  const OrderItem({
    required this.id,
    required this.name,
    this.productId,
    required this.quantity,
    required this.note,
    required this.isPaid,
    required this.isShipping,
    required this.createdAt,
  });

  factory OrderItem.create({
    required String name,
    String? productId,
    required int quantity,
    required String note,
    required bool isShipping,
  }) {
    return OrderItem(
      id: newId(),
      name: name.trim(),
      productId: productId,
      quantity: quantity,
      note: note.trim(),
      isPaid: false,
      isShipping: isShipping,
      createdAt: DateTime.now(),
    );
  }

  OrderItem copyWith({
    String? name,
    String? productId,
    int? quantity,
    String? note,
    bool? isPaid,
    bool? isShipping,
  }) => OrderItem(
    id: id,
    name: name ?? this.name,
    productId: productId ?? this.productId,
    quantity: quantity ?? this.quantity,
    note: note ?? this.note,
    isPaid: isPaid ?? this.isPaid,
    isShipping: isShipping ?? this.isShipping,
    createdAt: createdAt,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'product_id': productId,
    'quantity': quantity,
    'note': note,
    'is_paid': isPaid ? 1 : 0,
    'is_shipping': isShipping ? 1 : 0,
    'created_at': createdAt.millisecondsSinceEpoch,
  };

  factory OrderItem.fromMap(Map<String, Object?> m) => OrderItem(
    id: m['id'] as String,
    name: m['name'] as String,
    productId: m['product_id'] as String?,
    quantity: (m['quantity'] as num?)?.toInt() ?? 1,
    note: m['note'] as String? ?? '',
    isPaid: (m['is_paid'] as num?)?.toInt() == 1,
    isShipping: (m['is_shipping'] as num?)?.toInt() == 1,
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      (m['created_at'] as num?)?.toInt() ?? 0,
    ),
  );
}
