import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rongsokku_mobile/screens/admin/topup.dart';

void main() {
  testWidgets('admin decision preserves the uploaded proof image path', (
    tester,
  ) async {
    Map<String, dynamic>? updateBody;

    await http.runWithClient(
      () async {
        await tester.pumpWidget(const MaterialApp(home: TopupScreen()));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Setujui'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Setujui'));
        await tester.pumpAndSettle();

        expect(updateBody?['status'], 'disetujui');
        expect(updateBody?['proof_image'], 'uploads/topup_proofs/proof.jpg');
      },
      () => MockClient((request) async {
        final resource = request.url.queryParameters['resource'];
        if (request.method == 'GET' && resource == 'topups') {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': [
                {
                  'id': 12,
                  'code': 'TOP-12',
                  'collector_id': 7,
                  'amount': 50000,
                  'sender': 'Tester',
                  'status': 'menunggu',
                  'note': '',
                  'proof_image': 'uploads/topup_proofs/proof.jpg',
                  'collector_name': 'Lapak Tester',
                  'created_at': '2026-12-11',
                },
              ],
            }),
            200,
          );
        }

        if (request.method == 'PUT' && resource == 'topups') {
          updateBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                ...updateBody!,
                'id': 12,
                'created_at': '2026-12-11',
                'collector_name': 'Lapak Tester',
              },
            }),
            200,
          );
        }

        return http.Response(
          jsonEncode({'success': false, 'message': 'Unexpected request'}),
          400,
        );
      }),
    );
  });
}
