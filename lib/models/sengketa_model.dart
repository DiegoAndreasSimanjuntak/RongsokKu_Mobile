class SengketaModel {
  final int? id;
  final String code;
  final int requestId;
  final String complaint;
  final String collectorNote;
  final String resolution;
  final bool penalty;
  final String status;

  const SengketaModel({
    this.id,
    required this.code,
    required this.requestId,
    required this.complaint,
    this.collectorNote = '',
    this.resolution = '',
    this.penalty = false,
    this.status = 'menunggu',
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'code': code,
    'request_id': requestId,
    'complaint': complaint,
    'collector_note': collectorNote,
    'resolution': resolution,
    'penalty': penalty,
    'status': status,
  };

  factory SengketaModel.fromMap(Map<String, dynamic> map) => SengketaModel(
    id: int.tryParse(map['id']?.toString() ?? ''),
    code: map['code']?.toString() ?? '',
    requestId: int.tryParse(map['request_id']?.toString() ?? '') ?? 0,
    complaint: map['complaint']?.toString() ?? '',
    collectorNote: map['collector_note']?.toString() ?? '',
    resolution: map['resolution']?.toString() ?? '',
    penalty: map['penalty'] == true || map['penalty']?.toString() == '1',
    status: map['status']?.toString() ?? 'menunggu',
  );
}
