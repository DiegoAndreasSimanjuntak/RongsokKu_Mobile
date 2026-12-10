import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/pengepul_model.dart';
import '../../models/user_model.dart';
import '../../services/database_service.dart';
import '../../theme.dart';
import '../../widgets.dart';

class VerifikasiScreen extends StatefulWidget {
  const VerifikasiScreen({super.key});

  @override
  State<VerifikasiScreen> createState() => _VerifikasiScreenState();
}

class _VerifikasiScreenState extends State<VerifikasiScreen> {
  final Map<int, TextEditingController> _catatan = {};
  List<PengepulModel> _pending = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  @override
  void dispose() {
    for (final controller in _catatan.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _muat() async {
    try {
      final items = await DatabaseService.instance
          .getPengepul(filters: const {'is_verified': '0'});
      if (!mounted) return;
      setState(() {
        _pending = items;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      toast(context, 'Gagal memuat verifikasi: $error');
    }
  }

  Future<void> _putuskan(PengepulModel collector, {required bool approved}) async {
    final note = _catatan[collector.id]?.text.trim() ?? '';
    if (!approved && note.isEmpty) {
      toast(context, 'Isi catatan sebelum menolak pendaftaran');
      return;
    }
    if (collector.id == null) {
      toast(context, 'ID lapak tidak tersedia');
      return;
    }
    try {
      final service = DatabaseService.instance;
      final updatedCollector = PengepulModel(
        id: collector.id,
        userId: collector.userId,
        userEmail: collector.userEmail,
        name: collector.name,
        owner: collector.owner,
        phone: collector.phone,
        address: collector.address,
        district: collector.district,
        openTime: collector.openTime,
        closeTime: collector.closeTime,
        acceptedCategories: collector.acceptedCategories,
        distanceKm: collector.distanceKm,
        rating: collector.rating,
        transactionCount: collector.transactionCount,
        isOpen: collector.isOpen,
        isVerified: approved,
        reviewNote: approved ? '' : note,
      );
      await service.updatePengepul(collector.id!, updatedCollector);
      final users = await service.getUsers(
          filters: {'id': '${collector.userId}'});
      if (users.isEmpty || users.first.id == null) {
        throw const DatabaseException('Akun pemilik lapak tidak ditemukan.');
      }
      final user = users.first;
      await service.updateUser(
        user.id!,
        UserModel(
          id: user.id,
          name: user.name,
          email: user.email,
          phone: user.phone,
          role: user.role,
          status: approved ? 'active' : 'inactive',
        ),
      );
      if (!mounted) return;
      setState(() => _pending.removeWhere((item) => item.id == collector.id));
      _catatan.remove(collector.id)?.dispose();
      toast(context, approved ? 'Lapak disetujui' : 'Pendaftaran ditolak');
    } catch (error) {
      if (mounted) toast(context, 'Gagal memproses verifikasi: $error');
    }
  }

  String _initials(String value) => value
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .take(2)
      .map((part) => part[0].toUpperCase())
      .join();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: subBar('Verifikasi Pengepul',
          '${_pending.length} pendaftaran menunggu'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_pending.isEmpty)
            const EmptyState(
              icon: LucideIcons.circleCheck,
              title: 'Tidak ada pendaftaran menunggu',
              subtitle: 'Pendaftaran pengepul baru akan muncul di sini.',
            ),
          for (final collector in _pending) ...[
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      InitialAvatar(_initials(collector.name),
                          size: 44,
                          bg: AppColors.nilai100,
                          fg: AppColors.nilai700),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(collector.name, style: T.m),
                            Text(
                                '${collector.owner} · ${collector.userEmail}',
                                style: T.s),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const StatusPill('Menunggu Verifikasi', tone: Tone.orange),
                  const SizedBox(height: 14),
                  const Sep(),
                  const SizedBox(height: 4),
                  _KV('Telepon', collector.phone),
                  _KV('Alamat lapak',
                      '${collector.address}, ${collector.district}'),
                  _KV('Jam operasional',
                      '${collector.openTime}–${collector.closeTime}'),
                  _KV('Jenis diterima',
                      collector.acceptedCategories.join(', ')),
                  const SizedBox(height: 12),
                  const Row(
                    children: [
                      Expanded(child: _Dokumen(LucideIcons.user, 'Foto KTP')),
                      SizedBox(width: 10),
                      Expanded(child: _Dokumen(LucideIcons.store, 'Foto lapak')),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const FieldLabel(
                      'Catatan untuk pemohon (wajib jika ditolak)'),
                  const SizedBox(height: 8),
                  AppTextField(
                      hint: 'Contoh: foto KTP buram, unggah ulang',
                      controller: _catatan.putIfAbsent(
                          collector.id ?? -1, TextEditingController.new)),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlineButton(
                          label: 'Tolak',
                          color: AppColors.rose600,
                          onTap: () =>
                              _putuskan(collector, approved: false),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: PrimaryButton(
                          label: 'Setujui',
                          onTap: () => _putuskan(collector, approved: true),
                        ),
                      ),
                    ],
                  ),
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

class _KV extends StatelessWidget {
  final String k;
  final String v;
  const _KV(this.k, this.v);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Text(k, style: T.s),
          const SizedBox(width: 12),
          Expanded(
            child: Text(v, textAlign: TextAlign.right, style: T.label),
          ),
        ],
      ),
    );
  }
}

class _Dokumen extends StatelessWidget {
  final IconData icon;
  final String label;
  const _Dokumen(this.icon, this.label);

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(8),
      child: Column(
        children: [
          Container(
            height: 92,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.slate100,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 28, color: AppColors.slate400),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(label,
                    style: T.label.copyWith(color: AppColors.slate700)),
              ),
              const Icon(LucideIcons.circleCheck,
                  size: 16, color: AppColors.merk600),
            ],
          ),
        ],
      ),
    );
  }
}
