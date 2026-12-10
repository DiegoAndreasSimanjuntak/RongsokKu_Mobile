class CategoryModel {
  final int? id;
  final String name;
  final String emoji;

  const CategoryModel({this.id, required this.name, this.emoji = '♻️'});

  Map<String, dynamic> toMap() => {'id': id, 'name': name, 'emoji': emoji};

  factory CategoryModel.fromMap(Map<String, dynamic> map) => CategoryModel(
        id: int.tryParse(map['id']?.toString() ?? ''),
        name: map['name']?.toString() ?? '',
        emoji: map['emoji']?.toString() ?? '♻️',
      );
}
