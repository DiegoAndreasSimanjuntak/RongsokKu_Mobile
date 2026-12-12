import 'package:flutter_test/flutter_test.dart';
import 'package:rongsokku_mobile/models/harga_pengepul_model.dart';
import 'package:rongsokku_mobile/models/material_price_history_model.dart';
import 'package:rongsokku_mobile/models/pengepul_model.dart';
import 'package:rongsokku_mobile/utils/market_metrics.dart';

PengepulModel _collector(int id, double distance, double rating) =>
    PengepulModel(
      id: id,
      userId: id,
      name: 'Lapak $id',
      owner: 'Pemilik $id',
      phone: '',
      address: '',
      district: '',
      openTime: '',
      closeTime: '',
      distanceKm: distance,
      rating: rating,
    );

void main() {
  final indexPrices = {
    1: 2400,
    2: 2700,
    3: 3100,
    4: 4100,
    5: 2600,
    6: 5300,
    7: 12000,
    8: 500,
  };
  final prices = <HargaPengepulModel>[
    for (final entry in <int, List<int>>{
      1: [2500, 2800, 3200, 4000, 2700, 5500, 12500, 550],
      2: [2400, 2900, 3300, 4500, 3000, 5200, 13000, 600],
      3: [2000, 2300, 2800, 4800, 3100, 5800, 13500, 650],
    }.entries)
      for (final priceEntry in entry.value.indexed)
        HargaPengepulModel(
          collectorId: entry.key,
          materialId: priceEntry.$1 + 1,
          price: priceEntry.$2,
        ),
  ];
  final collectors = [
    _collector(1, 1.2, 4.9),
    _collector(2, 2.8, 4.7),
    _collector(3, 4.1, 4.8),
  ];

  test('tiga chip menghasilkan urutan sesuai definisi dan data seed', () {
    List<int> ids(CollectorSortMode mode) => rankCollectors(
      collectors: collectors,
      prices: prices,
      indexPrices: indexPrices,
      mode: mode,
    ).map((rank) => rank.collector.id!).toList();

    expect(ids(CollectorSortMode.nearest), [1, 2, 3]);
    expect(ids(CollectorSortMode.highestPrice), [2, 3, 1]);
    expect(ids(CollectorSortMode.rating), [1, 3, 2]);
  });

  test(
    'perubahan mingguan membandingkan titik terbaru dengan titik tujuh hari',
    () {
      final history = [
        MaterialPriceHistoryModel(
          id: 1,
          materialId: 7,
          indexPrice: 100,
          recordedAt: DateTime(2026, 12, 1),
        ),
        MaterialPriceHistoryModel(
          id: 2,
          materialId: 7,
          indexPrice: 110,
          recordedAt: DateTime(2026, 12, 8),
        ),
      ];

      expect(weeklyPriceChangePercent(history), 10);
      expect(
        weeklyPriceChangePercent([
          history.first,
          MaterialPriceHistoryModel(
            id: 3,
            materialId: 7,
            indexPrice: 100,
            recordedAt: DateTime(2026, 12, 8),
          ),
        ]),
        0,
      );
      expect(weeklyPriceChangePercent([history.last]), isNull);
    },
  );
}
