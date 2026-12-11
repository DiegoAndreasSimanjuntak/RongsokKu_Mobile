import 'model_helpers.dart';

class PengepulModel {
  final int? id;
  final int userId;
  final String userEmail;
  final String name;
  final String owner;
  final String phone;
  final String address;
  final String district;
  final String openTime;
  final String closeTime;
  final List<String> acceptedCategories;
  final double distanceKm;
  final double rating;
  final int transactionCount;
  final bool isOpen;
  final bool isVerified;
  final String reviewNote;
  final String ktpImage;
  final String shopImage;

  const PengepulModel({
    this.id,
    required this.userId,
    this.userEmail = '',
    required this.name,
    required this.owner,
    required this.phone,
    required this.address,
    required this.district,
    required this.openTime,
    required this.closeTime,
    this.acceptedCategories = const [],
    this.distanceKm = 0,
    this.rating = 0,
    this.transactionCount = 0,
    this.isOpen = true,
    this.isVerified = false,
    this.reviewNote = '',
    this.ktpImage = '',
    this.shopImage = '',
  });

  bool get verificationRejected => !isVerified && reviewNote.trim().isNotEmpty;
  String get verificationLabel => isVerified
      ? 'Terverifikasi'
      : verificationRejected
      ? 'Ditolak'
      : 'Menunggu Verifikasi';

  Map<String, dynamic> toMap() => {
    'id': id,
    'user_id': userId,
    'user_email': userEmail,
    'name': name,
    'owner': owner,
    'phone': phone,
    'address': address,
    'district': district,
    'open_time': openTime,
    'close_time': closeTime,
    'accepted_categories': acceptedCategories,
    'distance_km': distanceKm,
    'rating': rating,
    'transaction_count': transactionCount,
    'is_open': isOpen,
    'is_verified': isVerified,
    'review_note': reviewNote,
    'ktp_image': ktpImage,
    'shop_image': shopImage,
  };

  factory PengepulModel.fromMap(Map<String, dynamic> map) => PengepulModel(
    id: int.tryParse(map['id']?.toString() ?? ''),
    userId: readInt(map['user_id']),
    userEmail: map['user_email']?.toString() ?? '',
    name: map['name']?.toString() ?? '',
    owner: map['owner']?.toString() ?? '',
    phone: map['phone']?.toString() ?? '',
    address: map['address']?.toString() ?? '',
    district: map['district']?.toString() ?? '',
    openTime: map['open_time']?.toString() ?? '',
    closeTime: map['close_time']?.toString() ?? '',
    acceptedCategories: readStringList(map['accepted_categories']),
    distanceKm: readDouble(map['distance_km']),
    rating: readDouble(map['rating']),
    transactionCount: readInt(map['transaction_count']),
    isOpen: readBool(map['is_open']),
    isVerified: readBool(map['is_verified']),
    reviewNote: map['review_note']?.toString() ?? '',
    ktpImage: map['ktp_image']?.toString() ?? '',
    shopImage: map['shop_image']?.toString() ?? '',
  );
}
