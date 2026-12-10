import 'model_helpers.dart';

class BarangModel {
  final int? id;
  final String name;
  final String category;
  final String emoji;
  final int priceMin;
  final int priceMax;
  final int indexPrice;

  const BarangModel({
    this.id,
    required this.name,
    required this.category,
    this.emoji = '♻️',
    required this.priceMin,
    required this.priceMax,
    required this.indexPrice,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'category': category,
        'emoji': emoji,
        'price_min': priceMin,
        'price_max': priceMax,
        'index_price': indexPrice,
      };

  factory BarangModel.fromMap(Map<String, dynamic> map) => BarangModel(
        id: int.tryParse(map['id']?.toString() ?? ''),
        name: map['name']?.toString() ?? '',
        category: map['category']?.toString() ?? '',
        emoji: map['emoji']?.toString() ?? '♻️',
        priceMin: readInt(map['price_min']),
        priceMax: readInt(map['price_max']),
        indexPrice: readInt(map['index_price']),
      );
}
