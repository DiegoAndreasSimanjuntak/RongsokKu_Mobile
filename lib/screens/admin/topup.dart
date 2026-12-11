import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../theme.dart';
import '../../widgets.dart';
import '../../models/topup_model.dart';
import '../../services/database_service.dart';
import 'shell.dart';

enum _St { menunggu, disetujui, ditolak }

class _Topup {
  final int? id;
  final int collectorId;
  final String kode, lapak, inisial, waktu, nominal, pengirim, catatan, bukti;
  final int amount;
  _St status;
  _Topup({
    required this.id,
    required this.collectorId,
    required this.kode,
    required this.lapak,
    required this.inisial,
    required this.waktu,
    required this.nominal,
    required this.amount,
    required this.pengirim,
    required this.status,
    required this.catatan,
    required this.bukti,
  });

  factory _Topup.fromModel(TopupModel model) {
    final name = model.collectorName;
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();
    return _Topup(
      id: model.id,
      collectorId: model.collectorId,
      kode: model.code,
      lapak: name,
      inisial: initials,
      waktu: model.createdAt,
      nominal: rupiah(model.amount),
      amount: model.amount,
      pengirim: model.sender,
      status: _St.values.firstWhere(
        (value) => value.name == model.status,
        orElse: () => _St.menunggu,
      ),
      catatan: model.note,
      bukti: model.proofImage,
    );
  }
}

class TopupScreen extends StatefulWidget {
  const TopupScreen({super.key});

  @override
  State<TopupScreen> createState() => _TopupScreenState();
}

class _TopupScreenState extends State<TopupScreen> {
  int _filter = 0;
  final _data = <_Topup>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    try {
      final items = await DatabaseService.instance.getTopups();
      if (!mounted) return;
      setState(() {
        _data
          ..clear()
          ..addAll(items.map(_Topup.fromModel));
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      toast(context, 'Gagal memuat top-up: $error');
    }
  }

  int _count(_St s) => _data.where((t) => t.status == s).length;

  Future<void> _putuskan(_Topup t, _St hasil) async {
    if (t.id == null) {
      toast(context, 'ID top-up tidak tersedia');
      return;
    }
    try {
      final saved = await DatabaseService.instance.updateTopup(
        t.id!,
        TopupModel(
          id: t.id,
          code: t.kode,
          collectorId: t.collectorId,
          amount: t.amount,
          sender: t.pengirim,
          status: hasil.name,
          note: t.catatan,
          proofImage: t.bukti,
        ),
      );
      if (!mounted) return;
      setState(
        () => t.status = _St.values.firstWhere(
          (value) => value.name == saved.status,
          orElse: () => _St.menunggu,
        ),
      );
    } catch (error) {
      if (mounted) toast(context, 'Gagal memproses top-up: $error');
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.slate900,
        content: Text(
          hasil == _St.disetujui
              ? '${t.kode} disetujui · saldo ${t.lapak} bertambah ${t.nominal}'
              : '${t.kode} ditolak · pengepul akan diberi tahu',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = _St.values[_filter];
    final shown = _data.where((t) => t.status == status).toList();
    return Scaffold(
      appBar: panelBar('Verifikasi Top-up', 'Bukti transfer dari pengepul'),
      bottomNavigationBar: adminNav(context, 2),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FilterChips(
            items: [
              'Menunggu (${_count(_St.menunggu)})',
              'Disetujui (${_count(_St.disetujui)})',
              'Ditolak (${_count(_St.ditolak)})',
            ],
            selected: _filter,
            onSelected: (i) => setState(() => _filter = i),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (shown.isEmpty)
            const EmptyState(
              icon: LucideIcons.wallet,
              title: 'Tidak ada top-up di sini',
              subtitle: 'Permintaan top-up akan muncul di halaman ini.',
            ),
          if (!_loading && shown.isNotEmpty && status == _St.menunggu) ...[
            const InfoBox(
              icon: LucideIcons.info,
              text:
                  'Cocokkan nominal & nama pengirim dengan mutasi rekening '
                  'RongsokKu sebelum menyetujui.',
              bg: AppColors.sky50,
              fg: AppColors.sky700,
            ),
            const SizedBox(height: 12),
          ],
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Column(
                children: [
                  const IconBox(
                    LucideIcons.circleCheck,
                    size: 48,
                    iconSize: 24,
                    radius: 14,
                  ),
                  const SizedBox(height: 12),
                  Text('Tidak ada top-up di sini', style: T.bodyBold),
                  Text('Semua permintaan sudah ditangani.', style: T.s),
                ],
              ),
            ),
          for (final t in shown) ...[
            status == _St.menunggu
                ? _PendingCard(
                    t,
                    onTolak: () => _putuskan(t, _St.ditolak),
                    onSetujui: () => _putuskan(t, _St.disetujui),
                  )
                : _HistoryCard(t),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _PendingCard extends StatelessWidget {
  final _Topup t;
  final VoidCallback onTolak;
  final VoidCallback onSetujui;
  const _PendingCard(this.t, {required this.onTolak, required this.onSetujui});

  @override
  Widget build(BuildContext context) {
    final proofUri = t.bukti.isEmpty
        ? null
        : t.id == null
        ? DatabaseService.instance.resolveUploadUri(t.bukti)
        : DatabaseService.instance.privateMediaUri('topup_proof', t.id!);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InitialAvatar(t.inisial, size: 40),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.lapak, style: T.bodyBold),
                    Text('${t.kode} · ${t.waktu}', style: T.s),
                  ],
                ),
              ),
              const StatusPill('Menunggu', tone: Tone.orange),
            ],
          ),
          const SizedBox(height: 14),
          Text('Nominal top-up', style: T.s),
          Text(t.nominal, style: T.xl.copyWith(color: AppColors.nilai700)),
          const SizedBox(height: 10),
          const Sep(),
          const _KV(
            'Rekening tujuan',
            'Konfirmasi rekening resmi kepada admin',
          ),
          _KV('Pengirim', t.pengirim),
          const SizedBox(height: 6),
          Container(
            height: 132,
            width: double.infinity,
            decoration: BoxDecoration(
              color: AppColors.slate100,
              borderRadius: BorderRadius.circular(12),
            ),
            child: proofUri == null
                ? const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          LucideIcons.receipt,
                          size: 28,
                          color: AppColors.slate400,
                        ),
                        SizedBox(height: 6),
                        Text('Bukti transfer belum diunggah'),
                      ],
                    ),
                  )
                : InkWell(
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (_) => Dialog(
                        child: InteractiveViewer(
                          child: Image.network(
                            proofUri.toString(),
                            headers:
                                DatabaseService.instance.privateMediaHeaders,
                            errorBuilder: (_, _, _) => const Padding(
                              padding: EdgeInsets.all(20),
                              child: Text('Bukti transfer tidak dapat dimuat.'),
                            ),
                          ),
                        ),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        proofUri.toString(),
                        width: double.infinity,
                        height: 132,
                        fit: BoxFit.cover,
                        headers: DatabaseService.instance.privateMediaHeaders,
                        errorBuilder: (_, _, _) => const Center(
                          child: Text('Gagal memuat bukti transfer.'),
                        ),
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlineButton(
                  label: 'Tolak',
                  color: AppColors.rose600,
                  onTap: onTolak,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PrimaryButton(label: 'Setujui', onTap: onSetujui),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  final _Topup t;
  const _HistoryCard(this.t);

  @override
  Widget build(BuildContext context) {
    final ok = t.status == _St.disetujui;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBox(
                ok ? LucideIcons.wallet : LucideIcons.x,
                size: 36,
                bg: ok ? AppColors.merk50 : AppColors.rose50,
                fg: ok ? AppColors.merk700 : AppColors.rose600,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.lapak, style: T.bodyBold),
                    Text('${t.kode} · ${t.waktu}', style: T.s),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    t.nominal,
                    style: T.bodyBold.copyWith(
                      color: ok ? AppColors.merk600 : AppColors.slate400,
                      decoration: ok ? null : TextDecoration.lineThrough,
                    ),
                  ),
                  Text(
                    ok ? 'Disetujui' : 'Ditolak',
                    style: T.xs.copyWith(
                      color: ok ? AppColors.merk700 : AppColors.rose600,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (t.catatan.isNotEmpty) ...[
            const SizedBox(height: 10),
            InfoBox(
              icon: LucideIcons.circleAlert,
              text: t.catatan,
              bg: AppColors.rose50,
              fg: AppColors.rose600,
            ),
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
      padding: const EdgeInsets.symmetric(vertical: 7),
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
