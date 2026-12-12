import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/sengketa_model.dart';
import '../../models/topup_model.dart';
import '../../models/pengepul_model.dart';
import '../../routes.dart';
import '../../services/database_service.dart';
import '../../theme.dart';
import '../../widgets.dart';
import 'shell.dart';

/// Tab "Lainnya" Admin: pintu masuk ke pengelolaan master data.
class AdminMenuScreen extends StatefulWidget {
  const AdminMenuScreen({super.key});

  @override
  State<AdminMenuScreen> createState() => _AdminMenuScreenState();
}

class _AdminMenuScreenState extends State<AdminMenuScreen> {
  int _pendingCollectors = 0;
  int _pendingTopups = 0;
  int _openDisputes = 0;

  @override
  void initState() {
    super.initState();
    _muatCounts();
  }

  Future<void> _muatCounts() async {
    try {
      final results = await Future.wait([
        DatabaseService.instance.getPengepul(
          filters: {'is_verified': '0', 'review_note': ''},
        ),
        DatabaseService.instance.getTopups(filters: {'status': 'menunggu'}),
        DatabaseService.instance.getSengketa(filters: {'status': 'menunggu'}),
      ]);
      if (!mounted) return;
      setState(() {
        _pendingCollectors = (results[0] as List<PengepulModel>).length;
        _pendingTopups = (results[1] as List<TopupModel>).length;
        _openDisputes = (results[2] as List<SengketaModel>).length;
      });
    } catch (error) {
      if (mounted) toast(context, 'Gagal memuat antrean moderasi: $error');
    }
  }

  Future<void> _bukaSengketa() async {
    await Navigator.pushNamed(context, R.sengketa);
    if (mounted) await _muatCounts();
  }

  Future<void> _bukaVerifikasi() async {
    await Navigator.pushNamed(context, R.verif);
    if (mounted) await _muatCounts();
  }

  Future<void> _keluar(BuildContext context) async {
    final ok = await confirmDialog(
      context,
      title: 'Keluar dari akun admin?',
      message: 'Kamu perlu masuk lagi untuk mengelola platform.',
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
    final user = DatabaseService.instance.currentUser;
    return Scaffold(
      appBar: panelBar('Lainnya', 'Pengelolaan platform', notif: false),
      bottomNavigationBar: adminNav(
        context,
        4,
        onVerificationReturned: _muatCounts,
        onSengketaReturned: _muatCounts,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AppCard(
            child: Row(
              children: [
                const InitialAvatar(
                  'AD',
                  size: 48,
                  circle: true,
                  bg: AppColors.slate900,
                  fg: AppColors.putih,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(user?.name ?? 'Admin RongsokKu', style: T.m),
                      Text(user?.email ?? '', style: T.s),
                    ],
                  ),
                ),
                const Pill(
                  'Pengelola',
                  bg: AppColors.merk50,
                  fg: AppColors.merk700,
                  fontSize: 10,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const SectionHeader('Master Data'),
          const SizedBox(height: 12),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                MenuTile(
                  icon: LucideIcons.tags,
                  title: 'Jenis & Harga Rongsok',
                  subtitle: 'Tambah, ubah, hapus harga acuan',
                  tag: 'CRUD',
                  onTap: () => Navigator.pushNamed(context, R.adHarga),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const SectionHeader('Moderasi'),
          const SizedBox(height: 12),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                MenuTile(
                  icon: LucideIcons.shieldCheck,
                  title: 'Verifikasi Pengepul',
                  subtitle: '$_pendingCollectors lapak menunggu',
                  onTap: _bukaVerifikasi,
                ),
                const Sep(),
                MenuTile(
                  icon: LucideIcons.wallet,
                  title: 'Verifikasi Top-up',
                  subtitle: '$_pendingTopups top-up menunggu verifikasi',
                  onTap: () => goTab(context, R.topup, R.adDash),
                ),
                const Sep(),
                MenuTile(
                  icon: LucideIcons.triangleAlert,
                  title: 'Sengketa',
                  subtitle: '$_openDisputes sengketa terbuka',
                  onTap: _bukaSengketa,
                ),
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
