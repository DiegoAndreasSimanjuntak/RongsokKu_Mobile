import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../models/pengepul_model.dart';
import '../../routes.dart';
import '../../services/database_service.dart';
import '../../theme.dart';
import '../../widgets.dart';

class PengepulVerificationGate extends StatefulWidget {
  final Widget child;

  const PengepulVerificationGate({super.key, required this.child});

  @override
  State<PengepulVerificationGate> createState() =>
      _PengepulVerificationGateState();
}

class _PengepulVerificationGateState extends State<PengepulVerificationGate> {
  PengepulModel? _collector;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final userId = DatabaseService.instance.currentUser?.id;
      if (userId == null) {
        throw const DatabaseException('Silakan masuk sebagai pengepul.');
      }
      final collectors = await DatabaseService.instance.getPengepul(
        filters: {'user_id': '$userId'},
      );
      if (collectors.isEmpty) {
        throw const DatabaseException('Profil lapak belum ditemukan.');
      }
      if (!mounted) return;
      setState(() {
        _collector = collectors.first;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _editProfile() async {
    await Navigator.pushNamed(context, R.lapak);
    if (mounted) await _muat();
  }

  Future<void> _logout() async {
    final confirmed = await confirmDialog(
      context,
      title: 'Keluar dari akun?',
      message: 'Kamu dapat masuk kembali untuk memeriksa status verifikasi.',
      confirm: 'Keluar',
      icon: LucideIcons.logOut,
    );
    if (!confirmed || !mounted) return;
    await DatabaseService.instance.logout();
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, R.beranda, (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final collector = _collector;
    if (!_loading && collector?.isVerified == true) return widget.child;

    return Scaffold(
      appBar: subBar('Status Verifikasi Lapak', collector?.name ?? 'Pengepul'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_error != null)
                  InfoBox(
                    icon: LucideIcons.circleAlert,
                    title: 'Status belum dapat dimuat',
                    text: _error!,
                    bg: AppColors.rose50,
                    fg: AppColors.rose700,
                  )
                else ...[
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(collector!.name, style: T.m),
                        const SizedBox(height: 8),
                        StatusPill(
                          collector.verificationLabel,
                          tone: collector.verificationRejected
                              ? Tone.rose
                              : Tone.orange,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          collector.verificationRejected
                              ? 'Pendaftaran ditolak. Perbaiki profil sesuai catatan admin, lalu admin dapat meninjau ulang.'
                              : 'Pendaftaran sedang menunggu pemeriksaan admin. Fitur transaksi akan tersedia setelah lapak disetujui.',
                          style: T.body,
                        ),
                        if (collector.verificationRejected) ...[
                          const SizedBox(height: 12),
                          InfoBox(
                            icon: LucideIcons.messageSquareWarning,
                            title: 'Catatan admin',
                            text: collector.reviewNote,
                            bg: AppColors.rose50,
                            fg: AppColors.rose700,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  InfoBox(
                    icon: LucideIcons.shieldCheck,
                    title: 'Akses terbatas',
                    text:
                        'Kamu tetap dapat melihat status dan memperbaiki profil. Menerima permintaan, mengatur harga, dan mengajukan top-up akan aktif setelah verifikasi.',
                    bg: AppColors.sky50,
                    fg: AppColors.sky700,
                  ),
                ],
              ],
            ),
      bottomNavigationBar: BottomActions(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_error != null)
              PrimaryButton(label: 'Coba Lagi', onTap: _muat)
            else
              PrimaryButton(
                label: 'Perbaiki Profil Lapak',
                icon: LucideIcons.pencil,
                onTap: _editProfile,
              ),
            const SizedBox(height: 8),
            OutlineButton(
              label: 'Keluar',
              color: AppColors.rose600,
              onTap: _logout,
            ),
          ],
        ),
      ),
    );
  }
}
