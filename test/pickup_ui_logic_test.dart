import 'package:flutter_test/flutter_test.dart';
import 'package:rongsokku_mobile/models/transaksi_model.dart';
import 'package:rongsokku_mobile/utils/pickup_ui_logic.dart';

void main() {
  group('Pemetaan status permintaan pengepul', () {
    test('setiap tab hanya memuat status yang sesuai', () {
      expect(requestMatchesCollectorTab(0, 'menunggu'), isTrue);
      expect(requestMatchesCollectorTab(0, 'dijadwalkan'), isFalse);
      expect(requestMatchesCollectorTab(1, 'dijadwalkan'), isTrue);
      expect(requestMatchesCollectorTab(1, 'dijemput'), isFalse);
      expect(requestMatchesCollectorTab(2, 'dijemput'), isTrue);
      expect(requestMatchesCollectorTab(2, 'ditimbang'), isTrue);
      expect(requestMatchesCollectorTab(3, 'selesai'), isTrue);
      expect(requestMatchesCollectorTab(3, 'dibatalkan'), isTrue);
    });

    test('tracker berurutan satu banding satu dan tidak tampil saat batal', () {
      expect(
        [
          pickupTrackerStep('menunggu'),
          pickupTrackerStep('dijadwalkan'),
          pickupTrackerStep('dijemput'),
          pickupTrackerStep('ditimbang'),
          pickupTrackerStep('selesai'),
        ],
        [1, 2, 3, 4, 5],
      );
      expect(pickupTrackerStep('dibatalkan'), isNull);
    });
  });

  test('peringatan selisih berat muncul di atas ambang 10%', () {
    expect(pickupWeightDifference(estimatedKg: 100, actualKg: 109), isNull);
    final difference = pickupWeightDifference(estimatedKg: 100, actualKg: 111);
    expect(difference?.percentage, 11);
    expect(difference?.aboveEstimate, isTrue);
  });

  test('filter kecamatan saya membandingkan kecamatan permintaan', () {
    final request = TransaksiModel(
      code: 'RSK-00001',
      userId: 1,
      collectorId: null,
      pickupDate: '2026-01-01',
      timeSlot: '08:00-10:00',
      address: const {'kecamatan': 'Karawang Barat'},
    );
    expect(
      openRequestMatchesFilter(
        request,
        'Kecamatan saya',
        collectorDistrict: 'karawang barat',
        materialCategories: const {},
      ),
      isTrue,
    );
    expect(
      openRequestMatchesFilter(
        request,
        'Kecamatan saya',
        collectorDistrict: 'Telukjambe',
        materialCategories: const {},
      ),
      isFalse,
    );
  });
}
