import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../routes.dart';
import '../../theme.dart';
import '../../widgets.dart';
import '../../models/pengepul_model.dart';
import '../../models/barang_model.dart';
import '../../services/database_service.dart';
import '../../models/harga_pengepul_model.dart';
import '../../utils/market_metrics.dart';

class CariScreen extends StatefulWidget {
  const CariScreen({super.key});

  @override
  State<CariScreen> createState() => _CariScreenState();
}

class _CariScreenState extends State<CariScreen> {
  int _filter = 0;
  List<PengepulModel> _pengepul = [];
  List<HargaPengepulModel> _prices = [];
  Map<int, int> _indexPrices = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    try {
      final result = await Future.wait([
        DatabaseService.instance.getPengepul(
          filters: const {'is_verified': '1'},
        ),
        DatabaseService.instance.getHargaPengepul(),
        DatabaseService.instance.getBarang(),
      ]);
      final items = result[0] as List<PengepulModel>;
      final prices = result[1] as List<HargaPengepulModel>;
      final materials = result[2] as List<BarangModel>;
      if (!mounted) return;
      setState(() {
        _pengepul = items;
        _prices = prices;
        _indexPrices = {
          for (final material in materials)
            if (material.id != null) material.id!: material.indexPrice,
        };
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      toast(context, 'Gagal memuat daftar pengepul: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final mode = switch (_filter) {
      1 => CollectorSortMode.highestPrice,
      2 => CollectorSortMode.rating,
      _ => CollectorSortMode.nearest,
    };
    final ranked = rankCollectors(
      collectors: _pengepul,
      prices: _prices,
      indexPrices: _indexPrices,
      mode: mode,
    );
    return Scaffold(
      appBar: subBar(
        'Cari Pengepul',
        '${_pengepul.length} lapak terverifikasi di dekatmu',
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          // Peta placeholder
          Container(
            height: 150,
            decoration: BoxDecoration(
              color: const Color(0xFFE8F2EC),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.line),
            ),
            child: Stack(
              children: [
                CustomPaint(
                  size: const Size(double.infinity, 150),
                  painter: _MapPainter(),
                ),
                const Positioned(
                  right: 8,
                  bottom: 6,
                  child: Text(
                    '© OpenStreetMap',
                    style: TextStyle(color: AppColors.inkMuted, fontSize: 10),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FilterChips(
            items: const ['Terdekat', 'Harga tertinggi', 'Rating'],
            selected: _filter,
            onSelected: (i) => setState(() => _filter = i),
          ),
          const SizedBox(height: 16),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_pengepul.isEmpty)
            const EmptyState(
              icon: LucideIcons.store,
              title: 'Belum ada lapak terverifikasi',
              subtitle: 'Pengepul yang tersedia akan muncul di sini.',
            ),
          for (final listing in ranked)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: AppCard(
                onTap: () => Navigator.pushNamed(
                  context,
                  R.detail,
                  arguments: listing.collector,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        InitialAvatar(
                          _inisial(listing.collector.name),
                          size: 44,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      listing.collector.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  const VerifiedBadge(),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  const Icon(
                                    LucideIcons.mapPin,
                                    size: 13,
                                    color: AppColors.inkMuted,
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    '${listing.collector.distanceKm.toStringAsFixed(1)} km  ',
                                    style: const TextStyle(
                                      color: AppColors.inkMuted,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  const Icon(
                                    LucideIcons.star,
                                    size: 13,
                                    color: AppColors.amber,
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    '${listing.collector.rating.toStringAsFixed(1)} · ${listing.collector.transactionCount} transaksi',
                                    style: const TextStyle(
                                      color: AppColors.inkMuted,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      listing.averageIndexPercent == null
                          ? 'Harga rata-rata belum tersedia'
                          : 'Harga rata-rata ${listing.averageIndexPercent!.toStringAsFixed(0)}% dari indeks',
                      style: T.s.copyWith(color: AppColors.slate600),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final t in listing.collector.acceptedCategories)
                          Pill(
                            t,
                            bg: AppColors.slate100,
                            fg: AppColors.slate600,
                            fontSize: 10,
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Icon(
                          Icons.circle,
                          size: 8,
                          color: listing.collector.isOpen
                              ? AppColors.emerald
                              : AppColors.inkMuted,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          listing.collector.isOpen
                              ? 'Buka · ${listing.collector.openTime}–${listing.collector.closeTime}'
                              : 'Tutup sementara',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: listing.collector.isOpen
                                ? AppColors.emerald
                                : AppColors.inkMuted,
                          ),
                        ),
                        const Spacer(),
                        Row(
                          children: const [
                            Text(
                              'Lihat lapak',
                              style: TextStyle(
                                color: AppColors.merk700,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Icon(
                              LucideIcons.chevronRight,
                              size: 18,
                              color: AppColors.emerald,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

String _inisial(String name) => name
    .trim()
    .split(RegExp(r'\s+'))
    .where(
      (word) =>
          word.isNotEmpty &&
          !{'lapak', 'pengepul'}.contains(word.toLowerCase()),
    )
    .take(2)
    .map((word) => word[0].toUpperCase())
    .join();

/// Garis-garis jalan + titik lokasi sederhana untuk placeholder peta.
class _MapPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final road = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6;
    canvas.drawLine(
      Offset(0, size.height * 0.4),
      Offset(size.width, size.height * 0.55),
      road,
    );
    canvas.drawLine(
      Offset(size.width * 0.3, 0),
      Offset(size.width * 0.5, size.height),
      road,
    );
    canvas.drawLine(
      Offset(size.width * 0.7, 0),
      Offset(size.width * 0.6, size.height),
      road,
    );

    final dot = Paint()..color = AppColors.emerald;
    for (final o in [
      Offset(size.width * 0.35, size.height * 0.3),
      Offset(size.width * 0.6, size.height * 0.35),
      Offset(size.width * 0.5, size.height * 0.65),
      Offset(size.width * 0.8, size.height * 0.6),
    ]) {
      canvas.drawCircle(o, 5, dot);
    }
    // Lokasi pengguna (biru)
    canvas.drawCircle(
      Offset(size.width * 0.45, size.height * 0.5),
      6,
      Paint()..color = const Color(0xFF2563EB),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
