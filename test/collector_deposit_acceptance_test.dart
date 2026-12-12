import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rongsokku_mobile/models/topup_model.dart';
import 'package:rongsokku_mobile/models/transaksi_model.dart';
import 'package:rongsokku_mobile/models/user_model.dart';
import 'package:rongsokku_mobile/services/database_service.dart';

void main() {
  test('a zero-balance collector cannot accept pickup requests', () {
    expect(collectorCanAcceptRequests(0), isFalse);
  });

  test('acceptance requires the configured minimum deposit', () {
    expect(collectorCanAcceptRequests(minimumCollectorDeposit - 1), isFalse);
    expect(collectorCanAcceptRequests(minimumCollectorDeposit), isTrue);
  });

  test('balance counts approved top-ups and completed commissions only', () {
    final balance = calculateCollectorBalance(
      const [
        TopupModel(
          code: 'TOP-APPROVED',
          collectorId: 1,
          amount: 50000,
          sender: 'Tester',
          status: 'disetujui',
        ),
        TopupModel(
          code: 'TOP-PENDING',
          collectorId: 1,
          amount: 100000,
          sender: 'Tester',
        ),
      ],
      const [
        TransaksiModel(
          code: 'RSK-DONE',
          userId: 1,
          collectorId: 1,
          pickupDate: '2026-12-11',
          timeSlot: '08.00-10.00',
          status: 'selesai',
          finalTotal: 20000,
        ),
        TransaksiModel(
          code: 'RSK-PENDING',
          userId: 1,
          collectorId: 1,
          pickupDate: '2026-12-11',
          timeSlot: '08.00-10.00',
          estimatedTotal: 100000,
        ),
      ],
    );

    expect(balance, 49000);
    expect(collectorCanAcceptRequests(balance), isFalse);
  });

  test(
    'request edits authenticate and omit status and locked prices',
    () async {
      DatabaseService.instance.currentUser = const UserModel(
        id: 2,
        name: 'Collector',
        email: 'collector@example.com',
        phone: '',
        role: 'pengepul',
        sessionToken: 'collector-session',
      );
      addTearDown(() => DatabaseService.instance.currentUser = null);

      await http.runWithClient(
        () async {
          final saved = await DatabaseService.instance.editPickupRequest(
            8,
            items: const [
              {'material_id': 3, 'weight_kg': 4},
            ],
            pickupDate: '2026-12-11',
            timeSlot: '08.00-10.00',
            notes: 'Ambil di garasi',
          );
          expect(saved.id, 8);
        },
        () => MockClient((request) async {
          expect(request.headers['authorization'], 'Bearer collector-session');
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body.keys.toSet(), {
            'items',
            'pickup_date',
            'time_slot',
            'notes',
          });
          expect(body['items'], [
            {'material_id': 3, 'weight_kg': 4},
          ]);
          body['id'] = 8;
          body['status'] = 'dijadwalkan';
          return http.Response(
            jsonEncode({'success': true, 'data': body}),
            200,
          );
        }),
      );
    },
  );
}
