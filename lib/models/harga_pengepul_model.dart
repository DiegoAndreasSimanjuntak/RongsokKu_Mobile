import 'model_helpers.dart';

class HargaPengepulModel {
  final int? id;
  final int collectorId;
  final int materialId;
  final int price;

  const HargaPengepulModel({
    this.id,
    required this.collectorId,
    required this.materialId,
    required this.price,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'collector_id': collectorId,
        'material_id': materialId,
        'price': price,
      };

  factory HargaPengepulModel.fromMap(Map<String, dynamic> map) =>
      HargaPengepulModel(
        id: int.tryParse(map['id']?.toString() ?? ''),
        collectorId: readInt(map['collector_id']),
        materialId: readInt(map['material_id']),
        price: readInt(map['price']),
      );
}
