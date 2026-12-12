import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../theme.dart';
import '../../widgets.dart';
import '../../models/barang_model.dart';
import '../../services/database_service.dart';
import '../../models/material_price_history_model.dart';
import '../../models/market_stats_model.dart';
import '../../utils/market_metrics.dart';

class HargaScreen extends StatefulWidget {
  const HargaScreen({super.key});

  @override
  State<HargaScreen> createState() => _HargaScreenState();
}

class _HargaScreenState extends State<HargaScreen> {
  int _filter = 0;
  String _cari = '';
  List<BarangModel> _data = [];
  List<MaterialPriceHistoryModel> _history = [];
  MarketStatsModel? _stats;
  bool _loading = true;

  List<String> get _filters {
    final categories = _data.map((item) => item.category).toSet().toList()
      ..sort();
    return ['Semua', ...categories];
  }

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    try {
      final result = await Future.wait([
        DatabaseService.instance.getBarang(),
        DatabaseService.instance.getPriceHistory(days: 35),
        DatabaseService.instance.getMarketStats(),
      ]);
      final items = result[0] as List<BarangModel>;
      final history = result[1] as List<MaterialPriceHistoryModel>;
      final stats = result[2] as MarketStatsModel;
      if (!mounted) return;
      setState(() {
        _data = items;
        _history = history;
        _stats = stats;
        _loading = false;
        _filter = 0;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      toast(context, 'Gagal memuat harga: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final averageChange = averageWeeklyPriceChangePercent(_history);
    final sparklinePoints = averageIndexHistory(_history);
    final trendColor = averageChange == null || averageChange == 0
        ? AppColors.merk50
        : averageChange > 0
        ? AppColors.nilai500
        : AppColors.rose100;
    final trendIcon = averageChange == null || averageChange == 0
        ? LucideIcons.minus
        : averageChange > 0
        ? LucideIcons.trendingUp
        : LucideIcons.trendingDown;
    final shown = _data.where((item) {
      final categoryMatches =
          _filter == 0 || item.category == _filters[_filter];
      return categoryMatches &&
          item.name.toLowerCase().contains(_cari.toLowerCase());
    }).toList();
    final groups = <String, List<BarangModel>>{};
    for (final item in shown) {
      groups.putIfAbsent(item.category, () => []).add(item);
    }
    return Scaffold(
      appBar: subBar('Pusat Harga', 'Indeks acuan dan perubahan mingguan'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Kartu ringkasan
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.merk700,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Rata-rata perubahan minggu ini',
                        style: T.s.copyWith(color: AppColors.merk100),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.merk600,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(trendIcon, size: 12, color: trendColor),
                          const SizedBox(width: 4),
                          Text(
                            averageChange == null
                                ? 'Belum ada data'
                                : averageChange == 0
                                ? 'stabil'
                                : '${averageChange > 0 ? '+' : '−'}${averageChange.abs().toStringAsFixed(1).replaceAll('.', ',')}%',
                            style: T.xs.copyWith(color: trendColor),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${_data.length} jenis rongsok · ${_stats?.completedTransactions.toString() ?? '—'} transaksi',
                  style: T.m.copyWith(color: AppColors.putih),
                ),
                const SizedBox(height: 10),
                Sparkline(
                  points: sparklinePoints,
                  color: AppColors.nilai500,
                  height: 36,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppTextField(
            hint: 'Cari jenis rongsok…',
            icon: LucideIcons.search,
            onChanged: (value) => setState(() => _cari = value),
          ),
          const SizedBox(height: 12),
          FilterChips(
            items: _filters,
            selected: _filter,
            onSelected: (i) => setState(() => _filter = i),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (groups.isEmpty)
            const EmptyState(
              icon: LucideIcons.searchX,
              title: 'Harga belum tersedia',
              subtitle: 'Coba lagi setelah data harga dimuat.',
            ),
          for (final group in groups.entries) ...[
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    child: Row(
                      children: [
                        Text(
                          group.value.first.emoji,
                          style: const TextStyle(fontSize: 14),
                        ),
                        const SizedBox(width: 6),
                        Expanded(child: Text(group.key, style: T.bodyBold)),
                        Text('${group.value.length} jenis', style: T.s),
                      ],
                    ),
                  ),
                  for (final it in group.value) ...[
                    const Sep(),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          EmojiTile(it.emoji, size: 40),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(it.name, style: T.bodyBold),
                                Text(
                                  'Acuan ${rupiah(it.priceMin)}–${rupiah(it.priceMax)}/kg',
                                  style: T.s,
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(rupiah(it.indexPrice), style: T.bodyBold),
                              _PriceTrend(
                                percent: weeklyPriceChangePercent(
                                  _history
                                      .where(
                                        (point) => point.materialId == it.id,
                                      )
                                      .toList(),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _PriceTrend extends StatelessWidget {
  final double? percent;
  const _PriceTrend({required this.percent});

  @override
  Widget build(BuildContext context) {
    if (percent == null) {
      return Text('Belum ada data', style: T.xs);
    }
    return TrendText(percent!);
  }
}
