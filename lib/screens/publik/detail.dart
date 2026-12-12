import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../routes.dart';
import '../../models/barang_model.dart';
import '../../models/harga_pengepul_model.dart';
import '../../models/collector_metrics_model.dart';
import '../../models/pengepul_model.dart';
import '../../services/database_service.dart';
import '../../theme.dart';
import '../../widgets.dart';

class DetailScreen extends StatefulWidget {
  const DetailScreen({super.key});

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  PengepulModel? _collector;
  List<BarangModel> _materials = [];
  List<HargaPengepulModel> _prices = [];
  CollectorMetricsModel? _metrics;
  bool _loading = true;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _muat(ModalRoute.of(context)?.settings.arguments as PengepulModel?);
  }

  Future<void> _muat(PengepulModel? collector) async {
    if (collector?.id == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final result = await Future.wait([
        DatabaseService.instance.getHargaPengepul(
          filters: {'collector_id': '${collector!.id}'},
        ),
        DatabaseService.instance.getBarang(),
        DatabaseService.instance.getCollectorMetrics(collector.id!),
      ]);
      if (!mounted) return;
      setState(() {
        _collector = collector;
        _prices = result[0] as List<HargaPengepulModel>;
        _materials = result[1] as List<BarangModel>;
        _metrics = result[2] as CollectorMetricsModel;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      toast(context, 'Gagal memuat detail lapak: $error');
    }
  }

  String _initials(String value) => value
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .take(2)
      .map((part) => part[0].toUpperCase())
      .join();

  Future<void> _salinNomorWhatsApp() async {
    final phone = _collector?.phone.trim() ?? '';
    if (phone.isEmpty) {
      toast(context, 'Nomor WhatsApp lapak belum tersedia.');
      return;
    }
    try {
      await Clipboard.setData(ClipboardData(text: phone));
      if (mounted) toast(context, 'Nomor WhatsApp disalin');
    } on PlatformException {
      if (mounted) toast(context, 'Gagal menyalin nomor WhatsApp.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final collector = _collector;
    return Scaffold(
      appBar: subBar(
        collector?.name ?? 'Detail Lapak',
        collector == null
            ? ''
            : '${collector.district} · ${collector.distanceKm.toStringAsFixed(1)} km',
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : collector == null
          ? const EmptyState(
              icon: LucideIcons.store,
              title: 'Lapak tidak tersedia',
              subtitle: 'Pilih lapak dari daftar pengepul.',
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              children: [
                // Kartu identitas + statistik
                AppCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          InitialAvatar(_initials(collector.name), size: 52),
                          const SizedBox(width: 14),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                collector.name,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const VerifiedBadge(showText: true),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: _Stat(
                              collector.rating.toStringAsFixed(1),
                              'Rating',
                            ),
                          ),
                          const _VDivider(),
                          Expanded(
                            child: _Stat(
                              '${collector.transactionCount}',
                              'Transaksi',
                            ),
                          ),
                          const _VDivider(),
                          Expanded(
                            child: _Stat(
                              '${collector.distanceKm.toStringAsFixed(1)} km',
                              'Jarak',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (_metrics != null)
                  AppCard(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Rekam jejak objektif',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 16),
                        _MetricBar(
                          label: 'Ketepatan waktu',
                          percent: _metrics!.punctualityRate,
                        ),
                        const SizedBox(height: 14),
                        _MetricBar(
                          label: 'Tingkat penerimaan',
                          percent: _metrics!.acceptanceRate,
                        ),
                        const SizedBox(height: 14),
                        _MetricBar(
                          label: 'Kepatuhan harga',
                          percent: _metrics!.priceComplianceRate,
                        ),
                      ],
                    ),
                  ),
                if (_metrics != null) const SizedBox(height: 14),
                // Informasi lapak
                AppCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: const [
                          Text(
                            'Informasi lapak',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Spacer(),
                          Icon(
                            LucideIcons.info,
                            size: 18,
                            color: AppColors.inkMuted,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        '${collector.address}, ${collector.district}',
                        style: const TextStyle(
                          color: AppColors.inkMuted,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        collector.isOpen
                            ? 'Buka ${collector.openTime}–${collector.closeTime}'
                            : 'Tutup sementara',
                        style: TextStyle(
                          color: collector.isOpen
                              ? AppColors.emerald
                              : AppColors.inkMuted,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                // Harga beli per kg
                AppCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: const [
                          Text(
                            'Harga beli per kg',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Spacer(),
                          Text(
                            'Harga aktif',
                            style: TextStyle(
                              color: AppColors.inkMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if (_prices.isEmpty)
                        const Text(
                          'Lapak belum mengatur harga beli.',
                          style: TextStyle(
                            color: AppColors.inkMuted,
                            fontSize: 13,
                          ),
                        )
                      else
                        for (int i = 0; i < _prices.length; i++) ...[
                          if (i > 0)
                            const Divider(height: 24, color: AppColors.line),
                          Builder(
                            builder: (context) {
                              final price = _prices[i];
                              BarangModel? material;
                              for (final item in _materials) {
                                if (item.id == price.materialId) {
                                  material = item;
                                  break;
                                }
                              }
                              if (material == null) {
                                return const SizedBox.shrink();
                              }
                              final above = price.price > material.indexPrice;
                              return _HargaRow(
                                emoji: material.emoji,
                                name: material.name,
                                indeks: 'Indeks ${rupiah(material.indexPrice)}',
                                price: rupiah(price.price),
                                note: above
                                    ? 'di atas indeks'
                                    : 'sesuai indeks',
                                noteColor: above
                                    ? AppColors.emerald
                                    : AppColors.inkMuted,
                              );
                            },
                          ),
                        ],
                    ],
                  ),
                ),
              ],
            ),
      bottomNavigationBar: BottomActions(
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.slate200),
              ),
              child: IconButton(
                onPressed: _salinNomorWhatsApp,
                icon: const Icon(
                  LucideIcons.messageCircle,
                  size: 20,
                  color: AppColors.merk700,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: PrimaryButton(
                label: 'Ajukan Penjemputan',
                onTap: () =>
                    Navigator.pushNamed(context, R.a1, arguments: collector),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HargaRow extends StatelessWidget {
  final String emoji, name, indeks, price, note;
  final Color noteColor;
  const _HargaRow({
    required this.emoji,
    required this.name,
    required this.indeks,
    required this.price,
    required this.note,
    required this.noteColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(emoji, style: const TextStyle(fontSize: 22)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                indeks,
                style: const TextStyle(color: AppColors.inkMuted, fontSize: 12),
              ),
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              price,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(height: 2),
            Text(
              note,
              style: TextStyle(
                color: noteColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  final String value;
  final String label;
  const _Stat(this.value, this.label);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: const TextStyle(color: AppColors.inkMuted, fontSize: 12),
        ),
      ],
    );
  }
}

class _MetricBar extends StatelessWidget {
  final String label;
  final double? percent;
  const _MetricBar({required this.label, required this.percent});

  @override
  Widget build(BuildContext context) {
    final value = percent?.clamp(0.0, 100.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: T.label)),
            Text(
              percent == null
                  ? 'Belum ada data'
                  : '${percent!.toStringAsFixed(0)}%',
              style: T.s,
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: value == null ? 0 : value / 100,
            minHeight: 8,
            backgroundColor: AppColors.slate100,
            color: AppColors.merk600,
          ),
        ),
      ],
    );
  }
}

class _VDivider extends StatelessWidget {
  const _VDivider();
  @override
  Widget build(BuildContext context) =>
      Container(width: 1, height: 32, color: AppColors.line);
}
