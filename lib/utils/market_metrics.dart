import '../models/harga_pengepul_model.dart';
import '../models/material_price_history_model.dart';
import '../models/pengepul_model.dart';

enum CollectorSortMode { nearest, highestPrice, rating }

class CollectorListingRank {
  final PengepulModel collector;
  final double? averageIndexPercent;

  const CollectorListingRank({
    required this.collector,
    required this.averageIndexPercent,
  });
}

double? collectorAverageIndexPercent({
  required int collectorId,
  required List<HargaPengepulModel> prices,
  required Map<int, int> indexPrices,
}) {
  final ratios = <double>[];
  for (final price in prices) {
    if (price.collectorId != collectorId || price.price <= 0) continue;
    final indexPrice = indexPrices[price.materialId];
    if (indexPrice == null || indexPrice <= 0) continue;
    ratios.add(price.price / indexPrice);
  }
  if (ratios.isEmpty) return null;
  return ratios.reduce((sum, ratio) => sum + ratio) / ratios.length * 100;
}

List<CollectorListingRank> rankCollectors({
  required List<PengepulModel> collectors,
  required List<HargaPengepulModel> prices,
  required Map<int, int> indexPrices,
  required CollectorSortMode mode,
}) {
  final ranked = collectors
      .map(
        (collector) => CollectorListingRank(
          collector: collector,
          averageIndexPercent: collectorAverageIndexPercent(
            collectorId: collector.id ?? -1,
            prices: prices,
            indexPrices: indexPrices,
          ),
        ),
      )
      .toList();
  ranked.sort((a, b) {
    final order = switch (mode) {
      CollectorSortMode.nearest => a.collector.distanceKm.compareTo(
        b.collector.distanceKm,
      ),
      CollectorSortMode.highestPrice => _comparePriceRanks(a, b),
      CollectorSortMode.rating => b.collector.rating.compareTo(
        a.collector.rating,
      ),
    };
    if (order != 0) return order;
    return (a.collector.id ?? 0).compareTo(b.collector.id ?? 0);
  });
  return ranked;
}

int _comparePriceRanks(CollectorListingRank a, CollectorListingRank b) {
  final aPercent = a.averageIndexPercent;
  final bPercent = b.averageIndexPercent;
  if (aPercent == null) return bPercent == null ? 0 : 1;
  if (bPercent == null) return -1;
  return bPercent.compareTo(aPercent);
}

double? weeklyPriceChangePercent(List<MaterialPriceHistoryModel> history) {
  final dated = history.where((point) => point.recordedAt != null).toList()
    ..sort((a, b) => a.recordedAt!.compareTo(b.recordedAt!));
  if (dated.length < 2) return null;

  final latest = dated.last;
  final target = latest.recordedAt!.subtract(const Duration(days: 7));
  MaterialPriceHistoryModel? previous;
  var nearestDifference = const Duration(days: 36500);
  for (final point in dated.take(dated.length - 1)) {
    final timestamp = point.recordedAt!;
    if (!timestamp.isBefore(latest.recordedAt!)) continue;
    final difference = timestamp.difference(target).abs();
    if (difference < nearestDifference) {
      nearestDifference = difference;
      previous = point;
    }
  }
  if (previous == null ||
      nearestDifference > const Duration(days: 3) ||
      previous.indexPrice <= 0) {
    return null;
  }
  return (latest.indexPrice - previous.indexPrice) / previous.indexPrice * 100;
}

double? averageWeeklyPriceChangePercent(
  List<MaterialPriceHistoryModel> history,
) {
  final materialIds = history.map((point) => point.materialId).toSet();
  final changes = <double>[];
  for (final materialId in materialIds) {
    final change = weeklyPriceChangePercent(
      history.where((point) => point.materialId == materialId).toList(),
    );
    if (change != null) changes.add(change);
  }
  if (changes.isEmpty) return null;
  return changes.reduce((sum, change) => sum + change) / changes.length;
}

List<double> averageIndexHistory(List<MaterialPriceHistoryModel> history) {
  final byDate = <String, Map<int, MaterialPriceHistoryModel>>{};
  for (final point in history) {
    final recordedAt = point.recordedAt;
    if (recordedAt == null || point.materialId < 1) continue;
    final date =
        '${recordedAt.year.toString().padLeft(4, '0')}-'
        '${recordedAt.month.toString().padLeft(2, '0')}-'
        '${recordedAt.day.toString().padLeft(2, '0')}';
    final sameDay = byDate.putIfAbsent(date, () => {});
    final existing = sameDay[point.materialId];
    if (existing == null || existing.recordedAt!.isBefore(recordedAt)) {
      sameDay[point.materialId] = point;
    }
  }

  final dates = byDate.keys.toList()..sort();
  return [
    for (final date in dates)
      byDate[date]!.values
              .map((point) => point.indexPrice.toDouble())
              .reduce((sum, price) => sum + price) /
          byDate[date]!.length,
  ];
}
