import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rongsokku_mobile/models/user_model.dart';
import 'package:rongsokku_mobile/screens/admin/verifikasi.dart';
import 'package:rongsokku_mobile/services/database_service.dart';

void main() {
  testWidgets(
    'approved collector moves from pending count to decision history',
    (tester) async {
      DatabaseService.instance.currentUser = const UserModel(
        id: 9,
        name: 'Admin',
        email: 'admin@example.com',
        phone: '',
        role: 'admin',
      );
      addTearDown(() => DatabaseService.instance.currentUser = null);

      await http.runWithClient(
        () async {
          await tester.pumpWidget(const MaterialApp(home: VerifikasiScreen()));
          await tester.pumpAndSettle();

          expect(find.text('Perlu ditinjau (1)'), findsOneWidget);
          expect(find.text('Riwayat (1)'), findsOneWidget);

          await tester.ensureVisible(find.text('Setujui'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Setujui'));
          await tester.pumpAndSettle();

          expect(find.text('Perlu ditinjau (0)'), findsOneWidget);
          expect(find.text('Riwayat (2)'), findsOneWidget);
          expect(find.text('Terverifikasi'), findsNWidgets(2));
          expect(tester.takeException(), isNull);
        },
        () => MockClient((request) async {
          final resource = request.url.queryParameters['resource'];
          if (request.method == 'GET' && resource == 'collectors') {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': [
                  _collector(id: 1, name: 'Lapak Baru'),
                  _collector(id: 2, name: 'Lapak Lama', verified: true),
                ],
              }),
              200,
            );
          }
          if (request.method == 'PUT' && resource == 'collectors') {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': {...jsonDecode(request.body), 'id': 1},
              }),
              200,
            );
          }
          if (request.method == 'GET' && resource == 'users') {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': [
                  {
                    'id': 1,
                    'name': 'Lapak Baru',
                    'email': 'new@example.com',
                    'phone': '',
                    'role': 'pengepul',
                    'status': 'pending',
                  },
                ],
              }),
              200,
            );
          }
          if (request.method == 'PUT' && resource == 'users') {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': {...jsonDecode(request.body), 'id': 1},
              }),
              200,
            );
          }
          return http.Response(
            '{"success":false,"message":"Unexpected test request"}',
            500,
          );
        }),
      );
    },
  );
}

Map<String, dynamic> _collector({
  required int id,
  required String name,
  bool verified = false,
}) => {
  'id': id,
  'user_id': id,
  'user_email': '$name@example.com',
  'name': name,
  'owner': name,
  'phone': '',
  'address': '',
  'district': '',
  'open_time': '07.00',
  'close_time': '17.00',
  'accepted_categories': [],
  'is_open': 1,
  'is_verified': verified ? 1 : 0,
  'review_note': '',
};
