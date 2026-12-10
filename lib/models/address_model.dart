import 'model_helpers.dart';

class AddressModel {
  final int? id;
  final int userId;
  final String label;
  final String detail;
  final String kelurahan;
  final String kecamatan;
  final String patokan;
  final bool isPrimary;

  const AddressModel({
    this.id,
    required this.userId,
    required this.label,
    required this.detail,
    required this.kelurahan,
    required this.kecamatan,
    this.patokan = '',
    this.isPrimary = false,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'user_id': userId,
        'label': label,
        'detail': detail,
        'kelurahan': kelurahan,
        'kecamatan': kecamatan,
        'patokan': patokan,
        'is_primary': isPrimary,
      };

  factory AddressModel.fromMap(Map<String, dynamic> map) => AddressModel(
        id: int.tryParse(map['id']?.toString() ?? ''),
        userId: readInt(map['user_id']),
        label: map['label']?.toString() ?? '',
        detail: map['detail']?.toString() ?? '',
        kelurahan: map['kelurahan']?.toString() ?? '',
        kecamatan: map['kecamatan']?.toString() ?? '',
        patokan: map['patokan']?.toString() ?? '',
        isPrimary: readBool(map['is_primary']),
      );
}
