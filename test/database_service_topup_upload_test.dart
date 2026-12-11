import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rongsokku_mobile/models/topup_model.dart';
import 'package:rongsokku_mobile/services/database_service.dart';

void main() {
  test(
    'registerCollector sends both verification images and returns a session',
    () async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'rongsokku-register-test-',
      );
      addTearDown(() => temporaryDirectory.delete(recursive: true));
      final ktpImage = File('${temporaryDirectory.path}\\ktp.jpg')
        ..writeAsBytesSync([1, 2, 3]);
      final shopImage = File('${temporaryDirectory.path}\\shop.jpg')
        ..writeAsBytesSync([4, 5, 6]);

      final user = await http.runWithClient(
        () => DatabaseService.instance.registerCollector(
          name: 'Budi',
          email: 'budi@example.test',
          phone: '08123456789',
          password: 'rahasia123',
          shopName: 'Lapak Budi',
          shopAddress: 'Jl. Mawar 1',
          district: 'Karawang Barat',
          ktpImage: ktpImage,
          shopImage: shopImage,
        ),
        () => MockClient((request) async {
          expect(request.url.queryParameters['action'], 'register_collector');
          expect(
            request.headers['content-type'],
            startsWith('multipart/form-data; boundary='),
          );
          expect(request.body, contains('name="payload"'));
          expect(request.body, contains('"shop_name":"Lapak Budi"'));
          expect(
            request.body,
            contains('name="ktp_image"; filename="ktp.jpg"'),
          );
          expect(
            request.body,
            contains('name="shop_image"; filename="shop.jpg"'),
          );
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'id': 42,
                'name': 'Budi',
                'email': 'budi@example.test',
                'phone': '08123456789',
                'role': 'pengepul',
                'status': 'pending',
                'session_token': 'test-session',
              },
            }),
            201,
          );
        }),
      );

      expect(user.id, 42);
      expect(user.sessionToken, 'test-session');
    },
  );

  test('createTopup sends the proof image as multipart form data', () async {
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'rongsokku-topup-test-',
    );
    addTearDown(() => temporaryDirectory.delete(recursive: true));
    final proofImage = File('${temporaryDirectory.path}\\proof.png')
      ..writeAsBytesSync([1, 2, 3]);

    final result = await http.runWithClient(
      () => DatabaseService.instance.createTopup(
        const TopupModel(
          code: 'TOP-TEST',
          collectorId: 7,
          amount: 50000,
          sender: 'Tester',
        ),
        proofImage: proofImage,
      ),
      () => MockClient((request) async {
        expect(request, isA<http.Request>());
        expect(
          request.headers['content-type'],
          startsWith('multipart/form-data; boundary='),
        );
        expect(request.body, contains('name="code"'));
        expect(request.body, contains('TOP-TEST'));
        expect(request.body, contains('name="collector_id"'));
        expect(request.body, contains('name="amount"'));
        expect(request.body, contains('name="sender"'));
        expect(
          request.body,
          contains('name="proof_image"; filename="proof.png"'),
        );

        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'id': 12,
              'code': 'TOP-TEST',
              'collector_id': 7,
              'amount': 50000,
              'sender': 'Tester',
              'status': 'menunggu',
              'proof_image': 'uploads/topup_proofs/test.png',
            },
          }),
          201,
        );
      }),
    );

    expect(result.id, 12);
    expect(result.proofImage, 'uploads/topup_proofs/test.png');
  });
}
