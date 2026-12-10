import 'model_helpers.dart';

class RiwayatTransaksiModel {
  final int? id;
  final int requestId;
  final String status;
  final double finalWeight;
  final int finalTotal;
  final int commission;
  final Map<String, dynamic> details;

  const RiwayatTransaksiModel({
    this.id,
    required this.requestId,
    this.status = 'selesai',
    required this.finalWeight,
    required this.finalTotal,
    required this.commission,
    this.details = const {},
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'request_id': requestId,
    'status': status,
    'final_weight': finalWeight,
    'final_total': finalTotal,
    'commission': commission,
    'details': details,
  };

  factory RiwayatTransaksiModel.fromMap(Map<String, dynamic> map) =>
      RiwayatTransaksiModel(
        id: int.tryParse(map['id']?.toString() ?? ''),
        requestId: readInt(map['request_id']),
        status: map['status']?.toString() ?? 'selesai',
        finalWeight: readDouble(map['final_weight']),
        finalTotal: readInt(map['final_total']),
        commission: readInt(map['commission']),
        details: map['details'] is Map
            ? Map<String, dynamic>.from(map['details'])
            : const {},
      );
}
