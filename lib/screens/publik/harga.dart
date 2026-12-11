import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../theme.dart';
import '../../widgets.dart';
import '../../models/barang_model.dart';
import '../../services/database_service.dart';

class HargaScreen extends StatefulWidget {
  const HargaScreen({super.key});

  @override
  State<HargaScreen> createState() => _HargaScreenState();
}

class _HargaScreenState extends State<HargaScreen> {
  int _filter = 0;
  String _cari = '';
  List<BarangModel> _data = [];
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
      final items = await DatabaseService.instance.getBarang();
      if (!mounted) return;
      setState(() {
        _data = items;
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
      appBar: subBar('Pusat Harga', 'Indeks dari transaksi 30 hari terakhir'),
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
                          const Icon(
                            LucideIcons.trendingUp,
                            size: 12,
                            color: AppColors.merk50,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '+1,4%',
                            style: T.xs.copyWith(color: AppColors.merk50),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '21 jenis rongsok · 420 transaksi',
                  style: T.m.copyWith(color: AppColors.putih),
                ),
                const SizedBox(height: 10),
                const Sparkline(
                  points: [
                    3,
                    3.4,
                    3.1,
                    3.8,
                    3.6,
                    4.2,
                    4,
                    4.6,
                    4.4,
                    5,
                    4.9,
                    5.4,
                  ],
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
                              TrendText(0),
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
