import 'package:flutter_test/flutter_test.dart';
import 'package:rongsokku_mobile/models/transaksi_model.dart';

void main() {
  test('open requests and estimates deserialize without weighing data', () {
    final request = TransaksiModel.fromMap({
      'code': 'DEMO-RSK-OPEN-001',
      'user_id': 1,
      'collector_id': null,
      'status': 'menunggu',
      'items': [
        {'name': 'Kardus', 'weight_kg': 10},
      ],
    });

    expect(request.collectorId, isNull);
    expect(request.items.single['weight_kg'], 10);
    expect(request.items.single['actual_kg'], isNull);
    expect(request.toMap()['collector_id'], isNull);
  });

  test('legacy weighed items map their old weight to actual_kg', () {
    final request = TransaksiModel.fromMap({
      'code': 'legacy-weighed',
      'user_id': 1,
      'collector_id': 2,
      'status': 'ditimbang',
      'items': [
        {'name': 'Kardus', 'weight_kg': 8.6},
      ],
    });

    expect(request.items.single['weight_kg'], 8.6);
    expect(request.items.single['actual_kg'], 8.6);
  });

  test('new actual weight does not replace the estimated weight', () {
    final request = TransaksiModel.fromMap({
      'code': 'new-weighed',
      'user_id': 1,
      'collector_id': 2,
      'status': 'ditimbang',
      'items': [
        {'name': 'Kardus', 'weight_kg': 10, 'actual_kg': 8.6},
      ],
    });

    expect(request.items.single['weight_kg'], 10);
    expect(request.items.single['actual_kg'], 8.6);
  });
}
