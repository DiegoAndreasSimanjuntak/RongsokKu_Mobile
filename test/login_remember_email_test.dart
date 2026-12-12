import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rongsokku_mobile/routes.dart';
import 'package:rongsokku_mobile/screens/publik/masuk.dart';
import 'package:rongsokku_mobile/services/database_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _rememberedEmailKey = 'rongsokku.remembered_login_email';

void main() {
  tearDown(() {
    DatabaseService.instance.currentUser = null;
    DatabaseService.instance.onSessionExpired = null;
  });

  testWidgets('label dan email tersimpan dimuat otomatis', (tester) async {
    SharedPreferences.setMockInitialValues({
      _rememberedEmailKey: 'saved@example.test',
    });

    await tester.pumpWidget(
      MaterialApp(
        home: const MasukScreen(),
        routes: {R.wDash: (_) => const Scaffold(body: Text('Beranda warga'))},
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ingat email saya'), findsOneWidget);
    final emailField = tester.widget<TextFormField>(
      find.byType(TextFormField).first,
    );
    expect(emailField.controller?.text, 'saved@example.test');
  });

  testWidgets('email disimpan saja setelah pengguna memilih ingat email', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            home: const MasukScreen(),
            routes: {
              R.wDash: (_) => const Scaffold(body: Text('Beranda warga')),
            },
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Ingat email saya'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'warga@example.test',
        );
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'SandiRahasia1!',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
        await tester.pumpAndSettle();

        final preferences = await SharedPreferences.getInstance();
        expect(preferences.getKeys(), {_rememberedEmailKey});
        expect(
          preferences.getString(_rememberedEmailKey),
          'warga@example.test',
        );
      },
      () => MockClient((request) async {
        expect(request.url.queryParameters['resource'], 'auth');
        expect(request.url.queryParameters['action'], 'login');
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'id': 8,
              'name': 'Warga',
              'email': 'warga@example.test',
              'phone': '081234567890',
              'role': 'warga',
              'status': 'active',
              'session_token': 'session-token',
            },
          }),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
  });
}
