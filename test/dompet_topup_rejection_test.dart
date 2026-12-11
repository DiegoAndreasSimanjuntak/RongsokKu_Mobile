import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rongsokku_mobile/models/user_model.dart';
import 'package:rongsokku_mobile/screens/pengepul/dompet.dart';
import 'package:rongsokku_mobile/services/database_service.dart';

void main() {
  testWidgets('rejected top-up is shown in collector wallet', (tester) async {
    DatabaseService.instance.currentUser = const UserModel(
      id: 1,
      name: 'Tester',
      email: 'tester@example.com',
      phone: '',
      role: 'pengepul',
    );
    addTearDown(() => DatabaseService.instance.currentUser = null);

    await http.runWithClient(
      () async {
        await tester.pumpWidget(const MaterialApp(home: DompetScreen()));
        await tester.pumpAndSettle();

        expect(find.text('Top-up Rp 50.000 ditolak'), findsOneWidget);
        expect(find.text('Nomor rekening tidak sesuai'), findsOneWidget);
      },
      () => MockClient((request) async {
        final resource = request.url.queryParameters['resource'];
        final data = switch (resource) {
          'collectors' => [
            {
              'id': 1,
              'user_id': 1,
              'name': 'Lapak Tester',
              'owner': 'Tester',
              'phone': '',
              'address': '',
              'district': '',
              'open_time': '07.00',
              'close_time': '17.00',
              'accepted_categories': [],
              'is_open': 1,
              'is_verified': 1,
              'review_note': '',
            },
          ],
          'topups' => [
            {
              'id': 3,
              'code': 'TOP-3',
              'collector_id': 1,
              'amount': 50000,
              'sender': 'Tester',
              'status': 'ditolak',
              'note': 'Nomor rekening tidak sesuai',
              'proof_image': '',
              'collector_name': 'Lapak Tester',
              'created_at': '2026-12-11',
            },
          ],
          'pickup_requests' => <Map<String, dynamic>>[],
          _ => <Map<String, dynamic>>[],
        };
        return http.Response(jsonEncode({'success': true, 'data': data}), 200);
      }),
    );
  });
}
