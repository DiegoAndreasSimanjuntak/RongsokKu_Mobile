import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rongsokku_mobile/models/user_model.dart';
import 'package:rongsokku_mobile/screens/pengepul/verification_gate.dart';
import 'package:rongsokku_mobile/services/database_service.dart';

void main() {
  for (final scenario in [
    (verified: false, note: '', label: 'Menunggu Verifikasi'),
    (verified: false, note: 'Foto KTP buram', label: 'Ditolak'),
    (verified: true, note: '', label: 'Terverifikasi'),
  ]) {
    testWidgets(
      'collector ${scenario.label.toLowerCase()} has the correct access',
      (tester) async {
        DatabaseService.instance.currentUser = UserModel(
          id: 1,
          name: 'Tester',
          email: 'tester@example.com',
          phone: '',
          role: 'pengepul',
          status: scenario.verified
              ? 'active'
              : scenario.note.isNotEmpty
              ? 'inactive'
              : 'pending',
        );
        addTearDown(() => DatabaseService.instance.currentUser = null);

        await http.runWithClient(
          () async {
            await tester.pumpWidget(
              const MaterialApp(
                home: PengepulVerificationGate(child: Text('Fitur transaksi')),
              ),
            );
            await tester.pumpAndSettle();

            expect(
              find.text('Fitur transaksi'),
              scenario.verified ? findsOneWidget : findsNothing,
            );
            if (!scenario.verified) {
              expect(find.text(scenario.label), findsOneWidget);
            }
            if (scenario.note.isNotEmpty) {
              expect(find.text(scenario.note), findsOneWidget);
            }
          },
          () => MockClient(
            (_) async => http.Response(
              jsonEncode({
                'success': true,
                'data': [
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
                    'is_verified': scenario.verified ? 1 : 0,
                    'review_note': scenario.note,
                  },
                ],
              }),
              200,
            ),
          ),
        );
      },
    );
  }
}
