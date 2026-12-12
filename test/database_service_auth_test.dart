import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rongsokku_mobile/models/user_model.dart';
import 'package:rongsokku_mobile/services/database_service.dart';

void main() {
  final service = DatabaseService.instance;

  tearDown(() {
    service.currentUser = null;
    service.onSessionExpired = null;
  });

  test(
    '401 clears the session, notifies the app, and preserves API message',
    () async {
      service.currentUser = const UserModel(
        id: 8,
        name: 'Warga',
        email: 'warga@example.test',
        phone: '',
        role: 'warga',
        sessionToken: 'expired-token',
      );
      var sessionExpiredCalls = 0;
      service.onSessionExpired = () => sessionExpiredCalls++;

      await http.runWithClient(
        () async {
          await expectLater(
            service.getUsers(),
            throwsA(
              isA<DatabaseException>()
                  .having((error) => error.statusCode, 'statusCode', 401)
                  .having((error) => error.message, 'message', 'Sesi berakhir'),
            ),
          );
        },
        () => MockClient((request) async {
          expect(request.headers['authorization'], 'Bearer expired-token');
          return http.Response(
            jsonEncode({'success': false, 'message': 'Sesi berakhir'}),
            401,
          );
        }),
      );

      expect(service.currentUser, isNull);
      expect(sessionExpiredCalls, 1);
    },
  );

  test('409 exposes the API message and status code', () async {
    service.currentUser = const UserModel(
      id: 8,
      name: 'Warga',
      email: 'warga@example.test',
      phone: '',
      role: 'warga',
      sessionToken: 'valid-token',
    );

    await http.runWithClient(
      () async {
        await expectLater(
          service.getUsers(),
          throwsA(
            isA<DatabaseException>()
                .having((error) => error.statusCode, 'statusCode', 409)
                .having(
                  (error) => error.message,
                  'message',
                  'Permintaan sudah diambil',
                ),
          ),
        );
      },
      () => MockClient((_) async {
        return http.Response(
          jsonEncode({'success': false, 'message': 'Permintaan sudah diambil'}),
          409,
        );
      }),
    );
  });

  test(
    'deactivateUser sends the password with the bearer session and logs out',
    () async {
      service.currentUser = const UserModel(
        id: 8,
        name: 'Warga',
        email: 'warga@example.test',
        phone: '',
        role: 'warga',
        sessionToken: 'active-token',
      );

      await http.runWithClient(
        () => service.deactivateUser(8, 'Password123!'),
        () => MockClient((request) async {
          expect(request.method, 'POST');
          expect(request.url.queryParameters, {
            'resource': 'users',
            'action': 'deactivate',
            'id': '8',
          });
          expect(request.headers['authorization'], 'Bearer active-token');
          expect(jsonDecode(request.body), {'password': 'Password123!'});
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {'id': 8, 'status': 'inactive'},
            }),
            200,
          );
        }),
      );

      expect(service.currentUser, isNull);
    },
  );

  test('logout sends its bearer token and clears the local user', () async {
    service.currentUser = const UserModel(
      id: 8,
      name: 'Warga',
      email: 'warga@example.test',
      phone: '',
      role: 'warga',
      sessionToken: 'logout-token',
    );

    await http.runWithClient(
      service.logout,
      () => MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.queryParameters, {
          'resource': 'auth',
          'action': 'logout',
        });
        expect(request.headers['authorization'], 'Bearer logout-token');
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {'logged_out': true},
          }),
          200,
        );
      }),
    );

    expect(service.currentUser, isNull);
  });

  test('logout clears the local user when the API is unreachable', () async {
    service.currentUser = const UserModel(
      id: 8,
      name: 'Warga',
      email: 'warga@example.test',
      phone: '',
      role: 'warga',
      sessionToken: 'offline-token',
    );

    await http.runWithClient(
      service.logout,
      () => MockClient(
        (_) => Future<http.Response>.error(
          http.ClientException('API tidak tersedia'),
        ),
      ),
    );

    expect(service.currentUser, isNull);
  });

  test('updateUser includes old and new passwords when requested', () async {
    service.currentUser = const UserModel(
      id: 8,
      name: 'Warga',
      email: 'warga@example.test',
      phone: '',
      role: 'warga',
      sessionToken: 'profile-token',
    );

    await http.runWithClient(
      () async {
        await service.updateUser(
          8,
          service.currentUser!,
          oldPassword: 'OldPass123!',
          newPassword: 'NewPass123!',
        );
      },
      () => MockClient((request) async {
        expect(request.method, 'PUT');
        expect(request.headers['authorization'], 'Bearer profile-token');
        expect(jsonDecode(request.body), {
          'name': 'Warga',
          'email': 'warga@example.test',
          'phone': '',
          'avatar_image': '',
          'old_password': 'OldPass123!',
          'password': 'NewPass123!',
        });
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'id': 8,
              'name': 'Warga',
              'email': 'warga@example.test',
              'phone': '',
              'role': 'warga',
            },
          }),
          200,
        );
      }),
    );
  });
}
