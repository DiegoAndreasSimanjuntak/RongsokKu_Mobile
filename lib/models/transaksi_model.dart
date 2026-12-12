import 'model_helpers.dart';

class TransaksiModel {
  final int? id;
  final String code;
  final int userId;
  final int? collectorId;
  final String collectorName;
  final String userName;
  final String userPhone;
  final String status;
  final String pickupDate;
  final String timeSlot;
  final Map<String, dynamic> address;
  final String notes;
  final String cancelReason;
  final List<Map<String, dynamic>> items;
  final String? scheduledAt;
  final String? pickedAt;
  final String? weighedAt;
  final String? completedAt;
  final String? cancelledBy;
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
    this.userPhone = '',
    this.status = 'menunggu',
    required this.pickupDate,
    required this.timeSlot,
    this.address = const {},
    this.notes = '',
    this.cancelReason = '',
    this.items = const [],
    this.scheduledAt,
    this.pickedAt,
    this.weighedAt,
    this.completedAt,
    this.cancelledBy,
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
    'user_phone': userPhone,
    'status': status,
    'pickup_date': pickupDate,
    'time_slot': timeSlot,
    'address': address,
    'notes': notes,
    'cancel_reason': cancelReason,
    'items': items,
    'scheduled_at': scheduledAt,
    'picked_at': pickedAt,
    'weighed_at': weighedAt,
    'completed_at': completedAt,
    'cancelled_by': cancelledBy,
    'estimated_weight': estimatedWeight,
    'estimated_total': estimatedTotal,
    'final_weight': finalWeight,
    'final_total': finalTotal,
    'photo_image': photoImage,
  };

  factory TransaksiModel.fromMap(Map<String, dynamic> map) {
    final rawItems = map['items'];
    final status = map['status']?.toString() ?? 'menunggu';
    final items = rawItems is List
        ? rawItems.whereType<Map>().map((item) {
            final decoded = Map<String, dynamic>.from(item);
            if (!decoded.containsKey('actual_kg')) {
              decoded['actual_kg'] = switch (status) {
                'ditimbang' || 'selesai' => decoded['weight_kg'],
                _ => null,
              };
            }
            return decoded;
          }).toList()
        : <Map<String, dynamic>>[];
    final rawAddress = map['address'];
    return TransaksiModel(
      id: int.tryParse(map['id']?.toString() ?? ''),
      code: map['code']?.toString() ?? '',
      userId: readInt(map['user_id']),
      collectorId: map['collector_id'] == null
          ? null
          : int.tryParse(map['collector_id'].toString()),
      collectorName: map['collector_name']?.toString() ?? '',
      userName: map['user_name']?.toString() ?? '',
      userPhone: map['user_phone']?.toString() ?? '',
      status: status,
      pickupDate: map['pickup_date']?.toString() ?? '',
      timeSlot: map['time_slot']?.toString() ?? '',
      address: rawAddress is Map
          ? Map<String, dynamic>.from(rawAddress)
          : const {},
      notes: map['notes']?.toString() ?? '',
      cancelReason: map['cancel_reason']?.toString() ?? '',
      items: items,
      scheduledAt: map['scheduled_at']?.toString(),
      pickedAt: map['picked_at']?.toString(),
      weighedAt: map['weighed_at']?.toString(),
      completedAt: map['completed_at']?.toString(),
      cancelledBy: map['cancelled_by']?.toString(),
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
