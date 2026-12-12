class MarketStatsModel {
  final double totalKgSaved;
  final int completedTransactions;
  final int verifiedCollectors;

  const MarketStatsModel({
    required this.totalKgSaved,
    required this.completedTransactions,
    required this.verifiedCollectors,
  });

  factory MarketStatsModel.fromMap(Map<String, dynamic> map) =>
      MarketStatsModel(
        totalKgSaved:
            double.tryParse(map['total_kg_selesai']?.toString() ?? '') ?? 0,
        completedTransactions:
            int.tryParse(map['transaksi_selesai']?.toString() ?? '') ?? 0,
        verifiedCollectors:
            int.tryParse(map['pengepul_terverifikasi']?.toString() ?? '') ?? 0,
      );
}
