import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../routes.dart';
import '../../models/transaksi_model.dart';
import '../../services/database_service.dart';
import '../../theme.dart';
import '../../widgets.dart';
import 'shell.dart';

class PengepulDashboard extends StatefulWidget {
  const PengepulDashboard({super.key});

  @override
  State<PengepulDashboard> createState() => _PengepulDashboardState();
}

class _PengepulDashboardState extends State<PengepulDashboard> {
  String _namaLapak = 'Dashboard';
  List<TransaksiModel> _requests = [];
  int _collectorId = 0;
  int _saldo = 0;
  int _omzet = 0;
  double _berat = 0;
  bool _loading = true;
  bool _updating = false;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    try {
      final userId = DatabaseService.instance.currentUser?.id;
      if (userId == null) {
        throw const DatabaseException('Silakan masuk sebagai pengepul.');
      }
      final collectors = await DatabaseService.instance.getPengepul(
        filters: {'user_id': '$userId'},
      );
      if (collectors.isEmpty || collectors.first.id == null) {
        throw const DatabaseException('Profil pengepul belum tersedia.');
      }
      final collector = collectors.first;
      final requests = await DatabaseService.instance.getTransaksi(
        filters: {'collector_id': '${collector.id}'},
      );
      final topups = await DatabaseService.instance.getTopups(
        filters: {'collector_id': '${collector.id}'},
      );
      final completed = requests.where(
        (request) => request.status == 'selesai',
      );
      final revenue = completed.fold<int>(
        0,
        (sum, request) => sum + (request.finalTotal ?? request.estimatedTotal),
      );
      final weight = completed.fold<double>(
        0,
        (sum, request) =>
            sum + (request.finalWeight ?? request.estimatedWeight),
      );
      final balance = calculateCollectorBalance(topups, requests);
      if (!mounted) return;
      setState(() {
        _namaLapak = collector.name;
        _collectorId = collector.id!;
        _requests = requests;
        _saldo = balance;
        _omzet = revenue;
        _berat = weight;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      toast(context, 'Gagal memuat dashboard pengepul: $error');
    }
  }

  Future<void> _updateRequest(TransaksiModel request, String status) async {
    if (request.id == null || _updating) return;
    setState(() => _updating = true);
    final updated = TransaksiModel(
      id: request.id,
      code: request.code,
      userId: request.userId,
      collectorId: request.collectorId,
      collectorName: request.collectorName,
      userName: request.userName,
      status: status,
      pickupDate: request.pickupDate,
      timeSlot: request.timeSlot,
      address: request.address,
      notes: request.notes,
      cancelReason: status == 'dibatalkan'
          ? 'Ditolak oleh pengepul'
          : request.cancelReason,
      items: request.items,
      scheduledAt: request.scheduledAt,
      pickedAt: request.pickedAt,
      weighedAt: request.weighedAt,
      completedAt: request.completedAt,
      cancelledBy: request.cancelledBy,
      estimatedWeight: request.estimatedWeight,
      estimatedTotal: request.estimatedTotal,
      photoImage: request.photoImage,
    );
    try {
      if (status == 'dijadwalkan') {
        final balance = await DatabaseService.instance.getCollectorBalance(
          _collectorId,
        );
        if (!mounted) return;
        setState(() => _saldo = balance);
        if (!collectorCanAcceptRequests(balance)) {
          toast(
            context,
            'Saldo deposit minimal ${rupiah(minimumCollectorDeposit)} untuk menerima permintaan.',
          );
          return;
        }
      }
      final savedRequest = await DatabaseService.instance.updateTransaksi(
        request.id!,
        updated,
      );
      if (savedRequest.status != status) {
        throw const DatabaseException(
          'Status permintaan belum berhasil diperbarui.',
        );
      }
      if (!mounted) return;
      setState(() {
        _requests = _requests
            .map((item) => item.id == savedRequest.id ? savedRequest : item)
            .toList();
      });
      toast(
        context,
        status == 'dijadwalkan'
            ? 'Permintaan berhasil diterima'
            : 'Permintaan ditolak',
      );
    } catch (error) {
      if (mounted) toast(context, 'Gagal memperbarui permintaan: $error');
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = _requests
        .where((item) => item.status == 'menunggu')
        .toList();
    final request = pending.isEmpty ? null : pending.first;
    return Scaffold(
      appBar: panelBar('Dashboard', _namaLapak),
      bottomNavigationBar: pengepulNav(context, 0),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Kartu saldo deposit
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
                          const Icon(
                            LucideIcons.wallet,
                            size: 16,
                            color: AppColors.slate400,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Saldo deposit',
                              style: T.s.copyWith(color: AppColors.slate400),
                            ),
                          ),
                          Pill(
                            collectorCanAcceptRequests(_saldo)
                                ? 'Aktif menerima'
                                : 'Deposit kurang',
                            bg: collectorCanAcceptRequests(_saldo)
                                ? AppColors.merk600
                                : AppColors.orange50,
                            fg: collectorCanAcceptRequests(_saldo)
                                ? AppColors.merk50
                                : AppColors.orange700,
                            fontSize: 10,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        rupiah(_saldo),
                        style: T.xl.copyWith(color: AppColors.putih),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Minimum Rp 50.000 · komisi 5% dipotong saat transaksi selesai',
                        style: T.s.copyWith(color: AppColors.slate400),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: PrimaryButton.amber(
                              label: 'Isi Saldo',
                              onTap: () =>
                                  Navigator.pushNamed(context, R.dompet),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: PrimaryButton(
                              label: 'Riwayat',
                              color: AppColors.merk50,
                              fg: AppColors.merk800,
                              onTap: () =>
                                  Navigator.pushNamed(context, R.dompet),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _StatCard(
                        icon: LucideIcons.chartLine,
                        value: rupiah(_omzet),
                        label: 'Omzet 14 hari',
                      ),
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: _StatCard(
                        icon: LucideIcons.scale,
                        value: '${_berat.toStringAsFixed(1)} kg',
                        label: 'Ditimbang 14 hari',
                        amber: true,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SectionHeader(
                  'Permintaan Masuk',
                  action: '${pending.length} baru',
                  onAction: () => goTab(context, R.pMasuk, R.pDash),
                ),
                const SizedBox(height: 12),
                if (request == null)
                  const EmptyState(
                    icon: LucideIcons.inbox,
                    title: 'Tidak ada permintaan baru',
                    subtitle:
                        'Permintaan penjemputan baru akan tampil di sini.',
                  )
                else ...[
                  RequestCard(
                    code: request.code,
                    status: 'Menunggu Respons',
                    tone: Tone.orange,
                    title: request.userName,
                    schedule: '${request.pickupDate} · ${request.timeSlot}',
                    summary:
                        '${request.items.length} jenis · ±${request.estimatedWeight.toStringAsFixed(1)} kg',
                    amount: '± ${rupiah(request.estimatedTotal)}',
                    onTap: () => Navigator.pushNamed(context, R.pMasuk),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlineButton(
                          label: 'Tolak',
                          onTap: _updating
                              ? () {}
                              : () => _updateRequest(request, 'dibatalkan'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: PrimaryButton(
                          label: 'Terima & Jadwalkan',
                          onTap: _updating
                              ? () {}
                              : () => _updateRequest(request, 'dijadwalkan'),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final bool amber;
  const _StatCard({
    required this.icon,
    required this.value,
    required this.label,
    this.amber = false,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBox(
            icon,
            bg: amber ? AppColors.nilai50 : AppColors.merk50,
            fg: amber ? AppColors.nilai700 : AppColors.merk700,
          ),
          const SizedBox(height: 8),
          Text(value, style: T.l),
          const SizedBox(height: 2),
          Text(label, style: T.s),
        ],
      ),
    );
  }
}
