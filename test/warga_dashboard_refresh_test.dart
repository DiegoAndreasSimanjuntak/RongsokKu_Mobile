import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rongsokku_mobile/models/user_model.dart';
import 'package:rongsokku_mobile/screens/warga/dashboard.dart';
import 'package:rongsokku_mobile/screens/warga/shell.dart';
import 'package:rongsokku_mobile/services/database_service.dart';

void main() {
  testWidgets('dashboard refreshes active requests when returning to it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    DatabaseService.instance.currentUser = const UserModel(
      id: 1,
      name: 'Tester',
      email: 'tester@example.com',
      phone: '',
      role: 'warga',
    );
    addTearDown(() => DatabaseService.instance.currentUser = null);

    var requestExists = false;
    var requestStatus = 'menunggu';
    var requestCount = 0;
    String? requestedResource;

    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            home: const WargaDashboard(),
            navigatorObservers: [wargaRouteObserver],
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Belum ada permintaan berjalan'), findsOneWidget);

        final navigator = Navigator.of(
          tester.element(find.byType(WargaDashboard)),
        );
        unawaited(
          navigator.push<void>(
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('Rute sementara')),
            ),
          ),
        );
        await tester.pumpAndSettle();
        requestExists = true;
        navigator.pop();
        await tester.pumpAndSettle();

        expect(requestCount, 2);
        expect(requestedResource, 'pickup_requests');
        expect(find.textContaining('Gagal memuat ringkasan'), findsNothing);
        expect(find.text('RSK-REFRESH-1'), findsOneWidget);

        unawaited(
          navigator.push<void>(
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('Rute sementara')),
            ),
          ),
        );
        await tester.pumpAndSettle();
        requestStatus = 'selesai';
        navigator.pop();
        await tester.pumpAndSettle();

        expect(find.text('RSK-REFRESH-1'), findsNothing);
        expect(find.text('Belum ada permintaan berjalan'), findsOneWidget);
      },
      () => MockClient((request) async {
        requestCount++;
        requestedResource = request.url.queryParameters['resource'];
        return http.Response(
          jsonEncode({
            'success': true,
            'data': requestExists
                ? [
                    {
                      'id': 100,
                      'code': 'RSK-REFRESH-1',
                      'user_id': 1,
                      'collector_id': 2,
                      'collector_name': 'Lapak Tester',
                      'status': requestStatus,
                      'pickup_date': '2026-12-12',
                      'time_slot': '07.00–09.00',
                      'address': {'detail': 'Jl. Contoh'},
                      'items': [
                        {
                          'material_id': 1,
                          'name': 'Besi',
                          'emoji': '♻️',
                          'price': 500,
                          'weight_kg': 3,
                        },
                      ],
                      'estimated_weight': 3,
                      'estimated_total': 1500,
                      'final_weight': 3,
                      'final_total': 1500,
                    },
                  ]
                : [],
          }),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
  });
}
