import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:rongsokku_mobile/models/user_model.dart';
import 'package:rongsokku_mobile/screens/pengepul/dompet.dart';
import 'package:rongsokku_mobile/services/database_service.dart';

class _FakeImagePickerPlatform extends ImagePickerPlatform {
  _FakeImagePickerPlatform(this.filePath);

  final String filePath;

  @override
  Future<XFile?> getImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
  }) async {
    return XFile(filePath);
  }
}

void main() {
  testWidgets('top-up proof preview stays within dialog constraints', (
    tester,
  ) async {
    final temporaryDirectory = Directory.systemTemp.createTempSync(
      'rongsokku-topup-preview-',
    );
    addTearDown(() => temporaryDirectory.deleteSync(recursive: true));
    final imageFile = File(
      '${temporaryDirectory.path}${Platform.pathSeparator}proof.png',
    );
    imageFile.writeAsBytesSync(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/lCgAAAAASUVORK5CYII=',
      ),
    );

    final previousImagePicker = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _FakeImagePickerPlatform(imageFile.path);
    addTearDown(() => ImagePickerPlatform.instance = previousImagePicker);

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

        await tester.tap(find.text('Isi Saldo via Transfer'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pilih bukti transfer'));
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();

        expect(find.text('Ganti bukti transfer'), findsOneWidget);
        expect(find.byType(Image), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
      () => MockClient(
        (_) async => http.Response('{"success":true,"data":[]}', 200),
      ),
    );
  });

  testWidgets('top-up form requires a proof image before submission', (
    tester,
  ) async {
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

        await tester.tap(find.text('Isi Saldo via Transfer'));
        await tester.pumpAndSettle();
        expect(find.text('Ajukan top-up'), findsOneWidget);

        await tester.tap(find.text('Kirim'));
        await tester.pumpAndSettle();
        expect(find.text('Masukkan nominal lebih dari 0'), findsOneWidget);
        expect(find.text('Nama pengirim wajib diisi'), findsOneWidget);

        await tester.enterText(find.byType(TextFormField).at(0), '50000');
        await tester.enterText(find.byType(TextFormField).at(1), 'Tester');
        await tester.tap(find.text('Kirim'));
        await tester.pumpAndSettle();
        expect(find.text('Ajukan top-up'), findsOneWidget);
        expect(
          find.text('Pilih bukti transfer sebelum mengirim.'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
      () => MockClient(
        (_) async => http.Response('{"success":true,"data":[]}', 200),
      ),
    );
  });
}
