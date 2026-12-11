import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/pengepul_model.dart';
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
  List<PengepulModel> _decided = [];
  int _tab = 0;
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
      final items = await DatabaseService.instance.getPengepul();
      if (!mounted) return;
      setState(() {
        _pending = items
            .where((item) => !item.isVerified && !item.verificationRejected)
            .toList();
        _decided = items
            .where((item) => item.isVerified || item.verificationRejected)
            .toList();
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      toast(context, 'Gagal memuat verifikasi: $error');
    }
  }

  Future<void> _putuskan(
    PengepulModel collector, {
    required bool approved,
  }) async {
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
        ktpImage: collector.ktpImage,
        shopImage: collector.shopImage,
      );
      final savedCollector = await service.updatePengepul(
        collector.id!,
        updatedCollector,
      );
      final users = await service.getUsers(
        filters: {'id': '${collector.userId}'},
      );
      if (users.isEmpty || users.first.id == null) {
        throw const DatabaseException('Akun pemilik lapak tidak ditemukan.');
      }
      final user = users.first;
      await service.updateUser(
        user.id!,
        user.copyWith(status: approved ? 'active' : 'inactive'),
      );
      if (!mounted) return;
      setState(() {
        _pending.removeWhere((item) => item.id == collector.id);
        _decided.insert(0, savedCollector);
        _tab = 1;
      });
      _catatan.remove(collector.id)?.dispose();
      toast(
        context,
        approved
            ? 'Lapak disetujui dan dipindahkan ke riwayat'
            : 'Pendaftaran ditolak dan dipindahkan ke riwayat',
      );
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
    final shown = _tab == 0 ? _pending : _decided;
    return Scaffold(
      appBar: subBar(
        'Verifikasi Pengepul',
        '${_pending.length} pendaftaran perlu ditinjau',
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FilterChips(
            items: [
              'Perlu ditinjau (${_pending.length})',
              'Riwayat (${_decided.length})',
            ],
            selected: _tab,
            onSelected: (index) => setState(() => _tab = index),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (shown.isEmpty)
            const EmptyState(
              icon: LucideIcons.circleCheck,
              title: 'Belum ada data verifikasi',
              subtitle: 'Pendaftaran dan keputusan admin akan muncul di sini.',
            ),
          for (final collector in shown) ...[
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      InitialAvatar(
                        _initials(collector.name),
                        size: 44,
                        bg: AppColors.nilai100,
                        fg: AppColors.nilai700,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(collector.name, style: T.m),
                            Text(
                              '${collector.owner} · ${collector.userEmail}',
                              style: T.s,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  StatusPill(
                    collector.verificationLabel,
                    tone: collector.isVerified
                        ? Tone.merk
                        : collector.verificationRejected
                        ? Tone.rose
                        : Tone.orange,
                  ),
                  if (_tab == 1 && collector.verificationRejected) ...[
                    const SizedBox(height: 10),
                    InfoBox(
                      icon: LucideIcons.messageSquareWarning,
                      title: 'Catatan penolakan',
                      text: collector.reviewNote,
                      bg: AppColors.rose50,
                      fg: AppColors.rose700,
                    ),
                  ],
                  if (_tab == 0) ...[
                    const SizedBox(height: 14),
                    const Sep(),
                    const SizedBox(height: 4),
                    _KV('Telepon', collector.phone),
                    _KV(
                      'Alamat lapak',
                      '${collector.address}, ${collector.district}',
                    ),
                    _KV(
                      'Jam operasional',
                      '${collector.openTime}–${collector.closeTime}',
                    ),
                    _KV(
                      'Jenis diterima',
                      collector.acceptedCategories.join(', '),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _Dokumen(
                            icon: LucideIcons.user,
                            label: 'Foto KTP',
                            kind: 'collector_ktp',
                            id: collector.id,
                            available: collector.ktpImage.isNotEmpty,
                          ),
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: _Dokumen(
                            icon: LucideIcons.store,
                            label: 'Foto lapak',
                            kind: 'collector_shop',
                            id: collector.id,
                            available: collector.shopImage.isNotEmpty,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const FieldLabel(
                      'Catatan untuk pemohon (wajib jika ditolak)',
                    ),
                    const SizedBox(height: 8),
                    AppTextField(
                      hint: 'Contoh: foto KTP buram, unggah ulang',
                      controller: _catatan.putIfAbsent(
                        collector.id ?? -1,
                        () => TextEditingController(text: collector.reviewNote),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: OutlineButton(
                            label: 'Tolak',
                            color: AppColors.rose600,
                            onTap: () => _putuskan(collector, approved: false),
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
  final String kind;
  final int? id;
  final bool available;

  const _Dokumen({
    required this.icon,
    required this.label,
    required this.kind,
    required this.id,
    required this.available,
  });

  @override
  Widget build(BuildContext context) {
    final service = DatabaseService.instance;
    final imageUri = id == null ? null : service.privateMediaUri(kind, id!);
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
            child: !available || imageUri == null
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: 26, color: AppColors.slate400),
                      const SizedBox(height: 4),
                      Text(
                        'Belum diunggah',
                        style: T.xs.copyWith(color: AppColors.slate500),
                      ),
                    ],
                  )
                : InkWell(
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (_) => Dialog(
                        child: InteractiveViewer(
                          child: Image.network(
                            imageUri.toString(),
                            headers: service.privateMediaHeaders,
                            errorBuilder: (_, _, _) => const Padding(
                              padding: EdgeInsets.all(20),
                              child: Text('Foto tidak dapat dimuat.'),
                            ),
                          ),
                        ),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.network(
                        imageUri.toString(),
                        headers: service.privateMediaHeaders,
                        width: double.infinity,
                        height: 92,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            Icon(icon, size: 28, color: AppColors.slate400),
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: T.label.copyWith(color: AppColors.slate700),
                ),
              ),
              Icon(
                available ? LucideIcons.circleCheck : LucideIcons.circleAlert,
                size: 16,
                color: available ? AppColors.merk600 : AppColors.rose600,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
