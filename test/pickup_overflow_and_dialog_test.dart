import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rongsokku_mobile/routes.dart';
import 'package:rongsokku_mobile/models/user_model.dart';
import 'package:rongsokku_mobile/screens/publik/detail.dart';
import 'package:rongsokku_mobile/screens/warga/permintaan.dart';
import 'package:rongsokku_mobile/screens/warga/profil.dart';
import 'package:rongsokku_mobile/services/database_service.dart';
import 'package:rongsokku_mobile/widgets.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  testWidgets('lapak identity header fits a narrow scaled screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
          child: const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(18),
              child: CollectorIdentityHeader(
                name: 'Pengepul Mandiri Adiarsa (Demo)',
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('RequestCard truncates a long code and status without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: RequestCard(
              code: 'DEMO-RSK-DISPUTE-001-REQUEST-CODE-EXTRA-LONG',
              status: 'Menunggu konfirmasi warga',
              tone: Tone.violet,
              title: 'Warga',
              schedule: '14 Des · 08.00-10.00',
              summary: '2 jenis · 12.0 kg',
              amount: 'Rp 50.000',
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('reason dialog cancel closes safely with empty or entered text', (
    tester,
  ) async {
    await tester.pumpWidget(const _ReasonDialogHarness());
    await tester.tap(find.text('Buka dialog'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(find.text('Tolak permintaan'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Buka dialog'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Alasan sementara');
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(find.text('Tolak permintaan'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reason dialog remains open and validates an empty reason', (
    tester,
  ) async {
    await tester.pumpWidget(const _ReasonDialogHarness());
    await tester.tap(find.text('Buka dialog'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tolak'));
    await tester.pumpAndSettle();

    expect(find.text('Tolak permintaan'), findsOneWidget);
    expect(find.text('Alasan wajib diisi.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('request details show weight warning only above threshold', (
    tester,
  ) async {
    final request = _request(estimatedKg: 10, actualKg: 7);
    await tester.pumpWidget(_RequestDetailsHarness(request: request));
    await tester.tap(find.text('Buka rincian'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Berat Kardus 30% di bawah estimasi.'),
      findsOneWidget,
    );
    expect(find.textContaining('est. 10.0 kg → 7.0 kg'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    final requestWithinThreshold = _request(estimatedKg: 10, actualKg: 9.5);
    await tester.pumpWidget(
      _RequestDetailsHarness(request: requestWithinThreshold),
    );
    await tester.tap(find.text('Buka rincian'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Berat Kardus'), findsNothing);
    expect(find.textContaining('est. 10.0 kg → 9.5 kg'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('deactivating an account logs out and returns to home', (
    tester,
  ) async {
    final service = DatabaseService.instance;
    service.currentUser = const UserModel(
      id: 8,
      name: 'Warga Uji',
      email: 'warga@example.test',
      phone: '',
      role: 'warga',
      sessionToken: 'profile-token',
    );
    addTearDown(() => service.currentUser = null);
    final requests = <String>[];

    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            initialRoute: '/profil',
            routes: {
              '/profil': (_) => const ProfilScreen(),
              R.beranda: (_) => const Scaffold(body: Text('Beranda')),
            },
          ),
        );
        await tester.pumpAndSettle();
        await tester.dragUntilVisible(
          find.text('Nonaktifkan Akun'),
          find.byType(ListView),
          const Offset(0, -400),
        );
        await tester.tap(find.text('Nonaktifkan Akun'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byType(TextFormField).last,
          'WargaPass123!',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Nonaktifkan'));
        await tester.pumpAndSettle();

        expect(find.text('Beranda'), findsOneWidget);
        expect(find.text('Akun dinonaktifkan'), findsOneWidget);
        expect(service.currentUser, isNull);
        expect(requests, [
          'GET addresses',
          'POST users deactivate',
          'POST auth logout',
        ]);
        expect(tester.takeException(), isNull);
      },
      () => MockClient((request) async {
        final resource = request.url.queryParameters['resource'] ?? '';
        final action = request.url.queryParameters['action'] ?? '';
        if (request.method == 'GET' && resource == 'addresses') {
          requests.add('GET addresses');
        } else if (request.method == 'POST' &&
            resource == 'users' &&
            action == 'deactivate') {
          requests.add('POST users deactivate');
        } else if (request.method == 'POST' &&
            resource == 'auth' &&
            action == 'logout') {
          requests.add('POST auth logout');
        } else {
          requests.add('${request.method} $resource $action');
        }

        dynamic data = <String, dynamic>{};
        if (resource == 'addresses') {
          data = <dynamic>[];
        } else if (resource == 'users' && action == 'deactivate') {
          data = {'id': 8, 'status': 'inactive'};
        } else if (resource == 'auth' && action == 'logout') {
          data = {'logged_out': true};
        }
        return http.Response(jsonEncode({'success': true, 'data': data}), 200);
      }),
    );
  });
}

class _ReasonDialogHarness extends StatelessWidget {
  const _ReasonDialogHarness();

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => askReasonDialog(
              context,
              title: 'Tolak permintaan',
              confirm: 'Tolak',
            ),
            child: const Text('Buka dialog'),
          ),
        ),
      ),
    ),
  );
}

class _RequestDetailsHarness extends StatelessWidget {
  final PermintaanData request;

  const _RequestDetailsHarness({required this.request});

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                settings: RouteSettings(arguments: request),
                builder: (_) => const PermintaanDetailScreen(),
              ),
            ),
            child: const Text('Buka rincian'),
          ),
        ),
      ),
    ),
  );
}

PermintaanData _request({
  required double estimatedKg,
  required double actualKg,
}) => PermintaanData(
  id: null,
  kode: 'RSK-00008',
  lapak: 'Lapak Uji',
  status: StatusP.ditimbang,
  hari: 0,
  jam: 0,
  barang: [BarangData('📦', 'Kardus', 1000, estimatedKg, actualKg: actualKg)],
  beratFinal: actualKg,
  nilaiFinal: (actualKg * 1000).round(),
);
