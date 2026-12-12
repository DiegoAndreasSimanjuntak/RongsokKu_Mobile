import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../constants/environmental_impact.dart';
import '../../models/transaksi_model.dart';
import '../../services/database_service.dart';
import '../../theme.dart';
import '../../widgets.dart';
import 'shell.dart';

class DampakScreen extends StatefulWidget {
  const DampakScreen({super.key});

  @override
  State<DampakScreen> createState() => _DampakScreenState();
}

class _DampakScreenState extends State<DampakScreen> {
  List<TransaksiModel> _completed = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    try {
      final userId = DatabaseService.instance.currentUser?.id;
      if (userId == null) {
        throw const DatabaseException('Silakan masuk untuk melihat dampakmu.');
      }
      final requests = await DatabaseService.instance.getTransaksi(
        filters: {'user_id': '$userId'},
      );
      if (!mounted) return;
      setState(() {
        _completed = requests
            .where((request) => request.status == 'selesai')
            .toList();
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      toast(context, 'Gagal memuat dampak: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final weight = _completed.fold<double>(
      0,
      (sum, request) => sum + (request.finalWeight ?? request.estimatedWeight),
    );
    final estimatedCo2Kg = weight * kCo2AvoidedPerKgRecovered;
    final equivalentTrees = estimatedCo2Kg / kTreeAnnualCo2AbsorptionKg;
    final materialCount = _completed
        .expand((request) => request.items)
        .map(
          (item) => item['material_id']?.toString() ?? item['name']?.toString(),
        )
        .whereType<String>()
        .toSet()
        .length;
    final badges = [
      (
        LucideIcons.leaf,
        'Langkah Pertama',
        'Transaksi pertama',
        _completed.isNotEmpty,
      ),
      (
        LucideIcons.recycle,
        'Rutin Jemput',
        '5 transaksi selesai',
        _completed.length >= 5,
      ),
      (LucideIcons.box, 'Serba Ada', '5 jenis barang', materialCount >= 5),
    ];
    return Scaffold(
      appBar: subBar('Dampak & Lencana', 'Kontribusimu untuk lingkungan'),
      bottomNavigationBar: wargaNav(context, 4),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Kartu total
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppColors.merk800, AppColors.merk700],
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Total diselamatkan dari TPA',
                              style: T.s.copyWith(color: AppColors.merk100),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.nilai500,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  LucideIcons.trophy,
                                  size: 12,
                                  color: AppColors.slate900,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${_completed.length} transaksi',
                                  style: T.xs.copyWith(
                                    color: AppColors.slate900,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${weight.toStringAsFixed(1)} kg',
                        style: T.xl.copyWith(color: AppColors.putih),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: _MiniStat(
                              '${_completed.length}',
                              'transaksi',
                            ),
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: _MiniStat('$materialCount', 'jenis barang'),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _MiniStat(
                              '${weight.toStringAsFixed(1)} kg',
                              'ditimbang',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SectionHeader('Dampak Lingkungan (Estimasi)'),
                const SizedBox(height: 12),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${estimatedCo2Kg.toStringAsFixed(1)} kg CO₂ dicegah',
                        style: T.bodyBold,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Setara serapan tahunan ${equivalentTrees.toStringAsFixed(2)} pohon.',
                        style: T.s,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Perkiraan berdasarkan berat barang daur ulang, bukan pengukuran emisi aktual.',
                        style: T.xs.copyWith(color: AppColors.slate500),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SectionHeader(
                  'Lencana Saya',
                  action:
                      '${badges.where((item) => item.$4).length} dari ${badges.length}',
                ),
                const SizedBox(height: 12),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.82,
                  children: [
                    for (final badge in badges)
                      _Lencana(badge.$1, badge.$2, badge.$3, badge.$4),
                  ],
                ),
                const SizedBox(height: 16),
                AppCard(
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Menuju “Rutin Jemput”', style: T.bodyBold),
                          Text(
                            '${_completed.length.clamp(0, 5)}/5',
                            style: T.label.copyWith(color: AppColors.merk700),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: (_completed.length / 5)
                              .clamp(0.0, 1.0)
                              .toDouble(),
                          minHeight: 8,
                          backgroundColor: AppColors.slate100,
                          valueColor: AlwaysStoppedAnimation(AppColors.merk600),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String value;
  final String label;
  const _MiniStat(this.value, this.label);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.putih.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: T.m.copyWith(color: AppColors.putih)),
          Text(label, style: T.xs.copyWith(color: AppColors.merk100)),
        ],
      ),
    );
  }
}

class _Lencana extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool earned;
  const _Lencana(this.icon, this.title, this.subtitle, this.earned);

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: earned ? 1 : 0.55,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: earned ? AppColors.putih : AppColors.slate100,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: earned ? AppColors.slate200 : AppColors.slate100,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: earned ? AppColors.nilai100 : AppColors.slate200,
              ),
              child: Icon(
                icon,
                size: 20,
                color: earned ? AppColors.nilai700 : AppColors.slate400,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: T.label.copyWith(height: 1.2),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: T.xs.copyWith(
                color: AppColors.slate500,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
