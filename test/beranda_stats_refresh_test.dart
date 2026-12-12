import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rongsokku_mobile/screens/publik/beranda.dart';
import 'package:rongsokku_mobile/screens/warga/shell.dart';

void main() {
  testWidgets('beranda memuat ulang statistik saat pengguna kembali', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var stats = {
      'total_kg_selesai': 100,
      'transaksi_selesai': 1,
      'pengepul_terverifikasi': 3,
    };
    var statsRequests = 0;

    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            home: const BerandaScreen(),
            navigatorObservers: [wargaRouteObserver],
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('100 kg'), findsOneWidget);
        expect(find.text('1'), findsOneWidget);
        expect(find.text('3'), findsOneWidget);

        final navigator = Navigator.of(
          tester.element(find.byType(BerandaScreen)),
        );
        unawaited(
          navigator.push<void>(
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('Rute sementara')),
            ),
          ),
        );
        await tester.pumpAndSettle();
        stats = {
          'total_kg_selesai': 125,
          'transaksi_selesai': 2,
          'pengepul_terverifikasi': 4,
        };
        navigator.pop();
        await tester.pumpAndSettle();

        expect(statsRequests, 2);
        expect(find.text('125 kg'), findsOneWidget);
        expect(find.text('2'), findsOneWidget);
        expect(find.text('4'), findsOneWidget);
      },
      () => MockClient((request) async {
        final resource = request.url.queryParameters['resource'];
        final data = switch (resource) {
          'materials' => [
            {
              'id': 1,
              'name': 'Kardus',
              'category': 'Kertas',
              'price_min': 100,
              'price_max': 200,
              'index_price': 150,
            },
          ],
          'material_price_history' => [
            {
              'id': 1,
              'material_id': 1,
              'index_price': 150,
              'recorded_at': '2026-12-12 00:00:00',
            },
          ],
          'stats' => () {
            statsRequests++;
            return stats;
          }(),
          _ => <String, dynamic>{},
        };
        return http.Response(
          jsonEncode({'success': true, 'data': data}),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
  });
}
