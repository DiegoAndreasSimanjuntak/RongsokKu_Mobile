import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../routes.dart';
import '../../theme.dart';
import '../../widgets.dart';
import '../../models/transaksi_model.dart';
import '../../services/database_service.dart';
import '../../constants/environmental_impact.dart';
import 'permintaan.dart' show PermintaanData, statusInfo;
import 'shell.dart';

class WargaDashboard extends StatefulWidget {
  const WargaDashboard({super.key});

  @override
  State<WargaDashboard> createState() => _WargaDashboardState();
}

class _WargaDashboardState extends State<WargaDashboard> with RouteAware {
  List<TransaksiModel> _requests = [];
  bool _loading = true;
  PageRoute<dynamic>? _subscribedRoute;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is! PageRoute<dynamic> || route == _subscribedRoute) return;
    if (_subscribedRoute != null) wargaRouteObserver.unsubscribe(this);
    _subscribedRoute = route;
    wargaRouteObserver.subscribe(this, route);
  }

  @override
  void didPopNext() {
    _muat();
  }

  @override
  void dispose() {
    wargaRouteObserver.unsubscribe(this);
    super.dispose();
  }

  Future<void> _muat() async {
    final userId = DatabaseService.instance.currentUser?.id;
    if (userId == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final items = await DatabaseService.instance.getTransaksi(
        filters: {'user_id': '$userId'},
      );
      if (!mounted) return;
      setState(() {
        _requests = items;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      toast(context, 'Gagal memuat ringkasan: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = DatabaseService.instance.currentUser;
    final completed = _requests.where((item) => item.status == 'selesai');
    final totalReceived = completed.fold<int>(
      0,
      (total, item) => total + (item.finalTotal ?? item.estimatedTotal),
    );
    final totalWeight = _requests.fold<double>(
      0,
      (total, item) => total + item.estimatedWeight,
    );
    final active = _requests
        .where(
          (item) => item.status != 'selesai' && item.status != 'dibatalkan',
        )
        .take(2)
        .map(PermintaanData.fromModel)
        .toList();
    return Scaffold(
      appBar: panelBar('Dashboard', 'Halo, ${user?.name ?? 'Warga'} 👋'),
      bottomNavigationBar: wargaNav(context, 0),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Kartu sapaan
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.merk700, Color(0xFF069669)],
                stops: [0, 0.625],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Total diterima',
                  style: T.s.copyWith(color: AppColors.merk100),
                ),
                const SizedBox(height: 12),
                Text(
                  rupiah(totalReceived),
                  style: T.xl.copyWith(color: AppColors.putih),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _MiniPill('${completed.length} transaksi'),
                    SizedBox(width: 8),
                    _MiniPill('${totalWeight.toStringAsFixed(1)} kg rongsok'),
                  ],
                ),
                const SizedBox(height: 12),
                PrimaryButton.amber(
                  label: 'Ajukan Penjemputan',
                  onTap: () => Navigator.pushNamed(context, R.a1),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SectionHeader(
            'Permintaan Berjalan',
            action: 'Lihat semua',
            onAction: () => goTab(context, R.wPermintaan, R.wDash),
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (active.isEmpty)
            const EmptyState(
              icon: LucideIcons.inbox,
              title: 'Belum ada permintaan berjalan',
              subtitle: 'Ajukan penjemputan untuk mulai menjual rongsok.',
            )
          else
            for (final request in active) ...[
              const SizedBox(height: 12),
              Builder(
                builder: (context) {
                  final (label, tone) = statusInfo(request.status);
                  return RequestCard(
                    code: request.kode,
                    status: label,
                    tone: tone,
                    title: request.lapak,
                    schedule: request.jadwal,
                    summary: '${request.jenis} jenis · ±${request.kg} kg',
                    amount: '± ${rupiah(request.nilai)}',
                    onTap: () => Navigator.pushNamed(
                      context,
                      R.wPermintaanDetail,
                      arguments: request,
                    ),
                  );
                },
              ),
            ],
          const SizedBox(height: 16),
          const SectionHeader('Dampak Lingkunganmu'),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _DampakStat(
                  icon: LucideIcons.recycle,
                  value: '${totalWeight.toStringAsFixed(1)} kg',
                  label: 'diselamatkan',
                  onTap: () => Navigator.pushNamed(context, R.dampak),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _DampakStat(
                  icon: LucideIcons.leaf,
                  value:
                      '${(totalWeight * kCo2AvoidedPerKgRecovered).toStringAsFixed(1)} kg',
                  label: 'CO₂ dicegah (estimasi)',
                  onTap: () => Navigator.pushNamed(context, R.dampak),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniPill extends StatelessWidget {
  final String text;
  const _MiniPill(this.text);
  @override
  Widget build(BuildContext context) => Pill(
    text,
    bg: AppColors.merk600,
    fg: AppColors.merk50,
    fontSize: 10,
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
  );
}

class _DampakStat extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final VoidCallback onTap;
  const _DampakStat({
    required this.icon,
    required this.value,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBox(icon),
          const SizedBox(height: 8),
          Text(value, style: T.l),
          const SizedBox(height: 8),
          Text(label, style: T.s),
        ],
      ),
    );
  }
}
