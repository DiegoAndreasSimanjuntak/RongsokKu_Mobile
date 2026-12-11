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

  test('request updates include the authenticated collector session', () async {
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
        final saved = await DatabaseService.instance.updateTransaksi(
          8,
          const TransaksiModel(
            id: 8,
            code: 'RSK-8',
            userId: 1,
            collectorId: 2,
            pickupDate: '2026-12-11',
            timeSlot: '08.00-10.00',
            status: 'dijadwalkan',
          ),
        );
        expect(saved.status, 'dijadwalkan');
      },
      () => MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer collector-session');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        body['id'] = 8;
        return http.Response(jsonEncode({'success': true, 'data': body}), 200);
      }),
    );
  });
}
