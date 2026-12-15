import '../utils.dart';

/// Пользовательская категория материалов на складе.
class MaterialCategory {
  final String id;
  final String name;
  final DateTime createdAt;

  const MaterialCategory({
    required this.id,
    required this.name,
    required this.createdAt,
  });

  factory MaterialCategory.create({required String name}) {
    return MaterialCategory(
      id: newId(),
      name: name.trim(),
      createdAt: DateTime.now(),
    );
  }

  MaterialCategory copyWith({String? name}) =>
      MaterialCategory(id: id, name: name ?? this.name, createdAt: createdAt);

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'created_at': createdAt.millisecondsSinceEpoch,
  };

  factory MaterialCategory.fromMap(Map<String, Object?> m) => MaterialCategory(
    id: m['id'] as String,
    name: m['name'] as String,
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      (m['created_at'] as num?)?.toInt() ?? 0,
    ),
  );
}
