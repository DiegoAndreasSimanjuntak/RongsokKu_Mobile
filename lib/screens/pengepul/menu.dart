import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/pengepul_model.dart';
import '../../routes.dart';
import '../../services/database_service.dart';
import '../../theme.dart';
import '../../widgets.dart';
import 'shell.dart';

/// Tab "Lainnya" Pengepul: profil lapak, harga beli, dompet.
class PengepulMenuScreen extends StatefulWidget {
  const PengepulMenuScreen({super.key});

  @override
  State<PengepulMenuScreen> createState() => _PengepulMenuScreenState();
}

class _PengepulMenuScreenState extends State<PengepulMenuScreen> {
  PengepulModel? _collector;
  int _saldo = 0;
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
        throw const DatabaseException('Silakan masuk sebagai pengepul.');
      }
      final collectors = await DatabaseService.instance.getPengepul(
        filters: {'user_id': '$userId'},
      );
      if (collectors.isEmpty || collectors.first.id == null) {
        throw const DatabaseException('Profil pengepul belum tersedia.');
      }
      final collector = collectors.first;
      final topups = await DatabaseService.instance.getTopups(
        filters: {'collector_id': '${collector.id}'},
      );
      final requests = await DatabaseService.instance.getTransaksi(
        filters: {'collector_id': '${collector.id}'},
      );
      final credits = topups
          .where((topup) => topup.status == 'disetujui')
          .fold<int>(0, (sum, topup) => sum + topup.amount);
      final debits = requests
          .where((request) => request.status == 'selesai')
          .fold<int>(
            0,
            (sum, request) =>
                sum +
                (((request.finalTotal ?? request.estimatedTotal) * 0.05)
                    .round()),
          );
      if (!mounted) return;
      setState(() {
        _collector = collector;
        _saldo = credits - debits;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      toast(context, 'Gagal memuat profil pengepul: $error');
    }
  }

  String _initials(String value) => value
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .take(2)
      .map((part) => part[0].toUpperCase())
      .join();

  Future<void> _keluar(BuildContext context) async {
    final ok = await confirmDialog(
      context,
      title: 'Keluar dari akun?',
      message:
          'Kamu tidak akan menerima notifikasi permintaan baru '
          'sampai masuk lagi.',
      confirm: 'Keluar',
      icon: LucideIcons.logOut,
    );
    if (ok && context.mounted) {
      await DatabaseService.instance.logout();
      if (!context.mounted) return;
      Navigator.pushNamedAndRemoveUntil(context, R.beranda, (r) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = _collector?.name ?? 'Profil Lapak';
    return Scaffold(
      appBar: panelBar('Lainnya', name, notif: false),
      bottomNavigationBar: pengepulNav(context, 4),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                AppCard(
                  onTap: () => Navigator.pushNamed(context, R.lapak),
                  child: Row(
                    children: [
                      InitialAvatar(_initials(name), size: 52),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name, style: T.m),
                            const SizedBox(height: 4),
                            StatusPill(
                              _collector?.verificationLabel ??
                                  'Status tidak tersedia',
                              tone: _collector?.isVerified == true
                                  ? Tone.merk
                                  : _collector?.verificationRejected == true
                                  ? Tone.rose
                                  : Tone.orange,
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        LucideIcons.chevronRight,
                        size: 18,
                        color: AppColors.slate400,
                      ),
                    ],
                  ),
                ),
                if (_collector?.verificationRejected == true) ...[
                  const SizedBox(height: 12),
                  InfoBox(
                    icon: LucideIcons.circleAlert,
                    title: 'Pendaftaran ditolak',
                    text: _collector!.reviewNote,
                    bg: AppColors.rose50,
                    fg: AppColors.rose700,
                  ),
                ] else if (_collector?.isVerified != true) ...[
                  const SizedBox(height: 12),
                  const InfoBox(
                    icon: LucideIcons.info,
                    title: 'Menunggu verifikasi admin',
                    text:
                        'Lapak dan fitur transaksi belum tersedia sampai admin menyetujui pendaftaran.',
                    bg: AppColors.orange50,
                    fg: AppColors.orange700,
                  ),
                ],
                const SizedBox(height: 16),
                const SectionHeader('Kelola Lapak'),
                const SizedBox(height: 12),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      MenuTile(
                        icon: LucideIcons.store,
                        title: 'Profil Lapak',
                        subtitle: 'Alamat, jam buka, jenis diterima',
                        tag: 'CRUD',
                        onTap: () => Navigator.pushNamed(context, R.lapak),
                      ),
                      if (_collector?.isVerified == true) ...[
                        const Sep(),
                        MenuTile(
                          icon: LucideIcons.tags,
                          title: 'Harga Beli per kg',
                          subtitle: 'Tambah, ubah, hapus harga beli',
                          tag: 'CRUD',
                          onTap: () => Navigator.pushNamed(context, R.lapak),
                        ),
                        const Sep(),
                        MenuTile(
                          icon: LucideIcons.wallet,
                          title: 'Dompet & Saldo',
                          subtitle: 'Saldo ${rupiah(_saldo)}',
                          onTap: () => Navigator.pushNamed(context, R.dompet),
                        ),
                        const Sep(),
                        MenuTile(
                          icon: LucideIcons.chartLine,
                          title: 'Pusat Harga',
                          subtitle: 'Indeks harga pasar',
                          onTap: () => Navigator.pushNamed(context, R.harga),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: MenuTile(
                    icon: LucideIcons.logOut,
                    title: 'Keluar',
                    danger: true,
                    onTap: () => _keluar(context),
                  ),
                ),
              ],
            ),
    );
  }
}
