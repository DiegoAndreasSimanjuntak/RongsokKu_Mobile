import 'model_helpers.dart';

class TransaksiModel {
  final int? id;
  final String code;
  final int userId;
  final int collectorId;
  final String collectorName;
  final String userName;
  final String status;
  final String pickupDate;
  final String timeSlot;
  final Map<String, dynamic> address;
  final String notes;
  final String cancelReason;
  final List<Map<String, dynamic>> items;
  final double estimatedWeight;
  final int estimatedTotal;
  final double? finalWeight;
  final int? finalTotal;
  final String photoImage;

  const TransaksiModel({
    this.id,
    required this.code,
    required this.userId,
    required this.collectorId,
    this.collectorName = '',
    this.userName = '',
    this.status = 'menunggu',
    required this.pickupDate,
    required this.timeSlot,
    this.address = const {},
    this.notes = '',
    this.cancelReason = '',
    this.items = const [],
    this.estimatedWeight = 0,
    this.estimatedTotal = 0,
    this.finalWeight,
    this.finalTotal,
    this.photoImage = '',
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'code': code,
    'user_id': userId,
    'collector_id': collectorId,
    'collector_name': collectorName,
    'user_name': userName,
    'status': status,
    'pickup_date': pickupDate,
    'time_slot': timeSlot,
    'address': address,
    'notes': notes,
    'cancel_reason': cancelReason,
    'items': items,
    'estimated_weight': estimatedWeight,
    'estimated_total': estimatedTotal,
    'final_weight': finalWeight,
    'final_total': finalTotal,
    'photo_image': photoImage,
  };

  factory TransaksiModel.fromMap(Map<String, dynamic> map) {
    final rawItems = map['items'];
    final items = rawItems is List
        ? rawItems
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
        : <Map<String, dynamic>>[];
    final rawAddress = map['address'];
    return TransaksiModel(
      id: int.tryParse(map['id']?.toString() ?? ''),
      code: map['code']?.toString() ?? '',
      userId: readInt(map['user_id']),
      collectorId: readInt(map['collector_id']),
      collectorName: map['collector_name']?.toString() ?? '',
      userName: map['user_name']?.toString() ?? '',
      status: map['status']?.toString() ?? 'menunggu',
      pickupDate: map['pickup_date']?.toString() ?? '',
      timeSlot: map['time_slot']?.toString() ?? '',
      address: rawAddress is Map
          ? Map<String, dynamic>.from(rawAddress)
          : const {},
      notes: map['notes']?.toString() ?? '',
      cancelReason: map['cancel_reason']?.toString() ?? '',
      items: items,
      estimatedWeight:
          double.tryParse(map['estimated_weight']?.toString() ?? '') ?? 0,
      estimatedTotal: readInt(map['estimated_total']),
      finalWeight: map['final_weight'] == null
          ? null
          : double.tryParse(map['final_weight'].toString()),
      finalTotal: map['final_total'] == null
          ? null
          : readInt(map['final_total']),
      photoImage: map['photo_image']?.toString() ?? '',
    );
  }
}
