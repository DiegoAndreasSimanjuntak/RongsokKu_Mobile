class MaterialPriceHistoryModel {
  final int id;
  final int materialId;
  final int indexPrice;
  final DateTime? recordedAt;

  const MaterialPriceHistoryModel({
    required this.id,
    required this.materialId,
    required this.indexPrice,
    required this.recordedAt,
  });

  factory MaterialPriceHistoryModel.fromMap(Map<String, dynamic> map) =>
      MaterialPriceHistoryModel(
        id: int.tryParse(map['id']?.toString() ?? '') ?? 0,
        materialId: int.tryParse(map['material_id']?.toString() ?? '') ?? 0,
        indexPrice: int.tryParse(map['index_price']?.toString() ?? '') ?? 0,
        recordedAt: DateTime.tryParse(map['recorded_at']?.toString() ?? ''),
      );
}
