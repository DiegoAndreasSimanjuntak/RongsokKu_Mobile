import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../routes.dart';
import '../../models/barang_model.dart';
import '../../models/pengepul_model.dart';
import '../../models/sengketa_model.dart';
import '../../models/topup_model.dart';
import '../../models/transaksi_model.dart';
import '../../models/user_model.dart';
import '../../services/database_service.dart';
import '../../theme.dart';
import '../../widgets.dart';
import 'shell.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  bool _loading = true;
  int _completed = 0;
  int _activeUsers = 0;
  int _revenue = 0;
  int _materialCount = 0;
  List<PengepulModel> _pendingCollectors = [];
  List<TopupModel> _pendingTopups = [];
  List<SengketaModel> _openDisputes = [];

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    try {
      final results = await Future.wait([
        DatabaseService.instance.getTransaksi(),
        DatabaseService.instance.getUsers(filters: {'status': 'active'}),
        DatabaseService.instance.getPengepul(
          filters: {'is_verified': '0', 'review_note': ''},
        ),
        DatabaseService.instance.getTopups(filters: {'status': 'menunggu'}),
        DatabaseService.instance.getSengketa(filters: {'status': 'menunggu'}),
        DatabaseService.instance.getBarang(),
      ]);
      final requests = results[0] as List<TransaksiModel>;
      final users = results[1] as List<UserModel>;
      final collectors = results[2] as List<PengepulModel>;
      final topups = results[3] as List<TopupModel>;
      final disputes = results[4] as List<SengketaModel>;
      final materials = results[5] as List<BarangModel>;
      final completed = requests.where((item) => item.status == 'selesai');
      final revenue = completed.fold<int>(
        0,
        (sum, item) =>
            sum + (((item.finalTotal ?? item.estimatedTotal) * 0.05).round()),
      );
      if (!mounted) return;
      setState(() {
        _completed = completed.length;
        _activeUsers = users.length;
        _revenue = revenue;
        _materialCount = materials.length;
        _pendingCollectors = collectors;
        _pendingTopups = topups;
        _openDisputes = disputes;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      toast(context, 'Gagal memuat dashboard admin: $error');
    }
  }

  Future<void> _bukaSengketa([SengketaModel? dispute]) async {
    await Navigator.pushNamed(context, R.sengketa, arguments: dispute);
    if (mounted) await _muat();
  }

  Future<void> _bukaVerifikasi() async {
    await Navigator.pushNamed(context, R.verif);
    if (mounted) await _muat();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: panelBar('Dashboard Admin', 'Ringkasan platform'),
      bottomNavigationBar: adminNav(
        context,
        0,
        onVerificationReturned: _muat,
        onSengketaReturned: _muat,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Kartu pendapatan
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppColors.slate900,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Pendapatan komisi · 30 hari',
                              style: T.s.copyWith(color: AppColors.slate400),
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
                                  '+12%',
                                  style: T.xs.copyWith(color: AppColors.merk50),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        rupiah(_revenue),
                        style: T.xl.copyWith(color: AppColors.putih),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Total komisi dari transaksi selesai',
                        style: T.s.copyWith(color: AppColors.slate400),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _Stat(
                        LucideIcons.truck,
                        '$_completed',
                        'Transaksi selesai',
                        AppColors.merk50,
                        AppColors.merk700,
                      ),
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: _Stat(
                        LucideIcons.users,
                        '$_activeUsers',
                        'Pengguna aktif',
                        AppColors.sky50,
                        AppColors.sky700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const SectionHeader('Antrean Tindakan'),
                const SizedBox(height: 12),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _Antrean(
                        icon: LucideIcons.shieldCheck,
                        bg: AppColors.nilai50,
                        fg: AppColors.nilai700,
                        title: 'Verifikasi pengepul',
                        subtitle: _pendingCollectors.isEmpty
                            ? 'Tidak ada pengepul menunggu'
                            : '${_pendingCollectors.length} pengepul menunggu',
                        count: _pendingCollectors.length,
                        onTap: _bukaVerifikasi,
                      ),
                      const Sep(),
                      _Antrean(
                        icon: LucideIcons.wallet,
                        bg: AppColors.sky50,
                        fg: AppColors.sky700,
                        title: 'Verifikasi top-up',
                        subtitle: _pendingTopups.isEmpty
                            ? 'Tidak ada top-up menunggu'
                            : '${_pendingTopups.length} top-up menunggu',
                        count: _pendingTopups.length,
                        onTap: () => goTab(context, R.topup, R.adDash),
                      ),
                      const Sep(),
                      _Antrean(
                        icon: LucideIcons.triangleAlert,
                        bg: AppColors.rose50,
                        fg: AppColors.rose600,
                        title: 'Sengketa terbuka',
                        subtitle: _openDisputes.isEmpty
                            ? 'Tidak ada sengketa terbuka'
                            : '${_openDisputes.length} sengketa menunggu',
                        count: _openDisputes.length,
                        onTap: _bukaSengketa,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const SectionHeader('Master Data'),
                const SizedBox(height: 12),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: MenuTile(
                    icon: LucideIcons.tags,
                    title: 'Jenis & Harga Rongsok',
                    subtitle: '$_materialCount jenis · kelola harga acuan',
                    onTap: () => Navigator.pushNamed(context, R.adHarga),
                  ),
                ),
                const SizedBox(height: 16),
                if (_openDisputes.isNotEmpty) ...[
                  const SectionHeader('Sengketa terbaru'),
                  const SizedBox(height: 12),
                  AppCard(
                    child: MenuTile(
                      icon: LucideIcons.triangleAlert,
                      title: _openDisputes.first.code,
                      subtitle: _openDisputes.first.complaint,
                      onTap: () => _bukaSengketa(_openDisputes.first),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color bg;
  final Color fg;
  const _Stat(this.icon, this.value, this.label, this.bg, this.fg);

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBox(icon, bg: bg, fg: fg),
          const SizedBox(height: 8),
          Text(value, style: T.l),
          const SizedBox(height: 2),
          Text(label, style: T.s),
        ],
      ),
    );
  }
}

class _Antrean extends StatelessWidget {
  final IconData icon;
  final Color bg;
  final Color fg;
  final String title;
  final String subtitle;
  final int count;
  final VoidCallback onTap;
  const _Antrean({
    required this.icon,
    required this.bg,
    required this.fg,
    required this.title,
    required this.subtitle,
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            IconBox(icon, size: 36, bg: bg, fg: fg),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: T.bodyBold),
                  Text(subtitle, style: T.s),
                ],
              ),
            ),
            if (count > 0)
              Container(
                width: 20,
                height: 20,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: AppColors.rose600,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$count',
                  style: T.xs.copyWith(color: AppColors.putih),
                ),
              ),
            const SizedBox(width: 6),
            const Icon(
              LucideIcons.chevronRight,
              size: 18,
              color: AppColors.slate400,
            ),
          ],
        ),
      ),
    );
  }
}
