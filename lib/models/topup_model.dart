import 'model_helpers.dart';

class TopupModel {
  final int? id;
  final String code;
  final int collectorId;
  final int amount;
  final String sender;
  final String status;
  final String note;
  final String proofImage;
  final String collectorName;
  final String createdAt;

  const TopupModel({
    this.id,
    required this.code,
    required this.collectorId,
    required this.amount,
    required this.sender,
    this.status = 'menunggu',
    this.note = '',
    this.proofImage = '',
    this.collectorName = '',
    this.createdAt = '',
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'code': code,
        'collector_id': collectorId,
        'amount': amount,
        'sender': sender,
        'status': status,
        'note': note,
        'proof_image': proofImage,
        'collector_name': collectorName,
        'created_at': createdAt,
      };

  factory TopupModel.fromMap(Map<String, dynamic> map) => TopupModel(
        id: int.tryParse(map['id']?.toString() ?? ''),
        code: map['code']?.toString() ?? '',
        collectorId: readInt(map['collector_id']),
        amount: readInt(map['amount']),
        sender: map['sender']?.toString() ?? '',
        status: map['status']?.toString() ?? 'menunggu',
        note: map['note']?.toString() ?? '',
        proofImage: map['proof_image']?.toString() ?? '',
        collectorName: map['collector_name']?.toString() ?? '',
        createdAt: map['created_at']?.toString() ?? '',
      );
}
