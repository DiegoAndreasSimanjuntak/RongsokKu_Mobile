import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../routes.dart';
import '../../theme.dart';
import '../../widgets.dart';
import '../../models/transaksi_model.dart';
import '../../models/sengketa_model.dart';
import '../../services/database_service.dart';
import '../../utils/pickup_ui_logic.dart';
import '../../widgets/sengketa_status_info.dart';
import 'shell.dart';

// CRUD Anggota 1 — Warga (permintaan penjemputan).
//   Create : Ajukan penjemputan (ajukan.dart, 3 langkah)
//   Read   : Daftar permintaan (tab Aktif/Selesai/Dibatalkan) · Detail
//   Update : Edit barang, jadwal & catatan (selama belum dijemput)
//   Delete : Batalkan permintaan · Hapus dari riwayat

/// Satu barang dalam permintaan.
class BarangData {
  final String emoji, nama;
  final int harga;
  final int? materialId;
  final double? actualKg;
  double kg;
  BarangData(
    this.emoji,
    this.nama,
    this.harga,
    num kg, {
    this.materialId,
    this.actualKg,
  }) : kg = kg.toDouble();
  BarangData copy() => BarangData(
    emoji,
    nama,
    harga,
    kg,
    materialId: materialId,
    actualKg: actualKg,
  );
}

enum StatusP { menunggu, dijadwalkan, dijemput, ditimbang, selesai, dibatalkan }

/// Data permintaan penjemputan (hanya untuk tampilan).
class PermintaanData {
  int? id;
  final int userId;
  final int? collectorId;
  final String kode, lapak, alamat;
  String tanggal;
  Map<String, dynamic> addressData;
  StatusP status;
  int hari; // fallback indeks tanggal untuk data lama
  int jam; // indeks [jamList]
  String catatan, alasan;
  String photoImage;
  String? scheduledAt, pickedAt, weighedAt, completedAt, cancelledBy;
  List<BarangData> barang;
  double? beratFinal;
  int? nilaiFinal;

  PermintaanData({
    required this.kode,
    required this.lapak,
    required this.status,
    required this.hari,
    required this.jam,
    required this.barang,
    this.id,
    this.userId = 0,
    this.collectorId,
    this.tanggal = '',
    this.addressData = const {},
    this.alamat =
        'Jl. Tuparev No. 21, RT 03/RW 05, Adiarsa Timur, Karawang Barat',
    this.catatan = '',
    this.alasan = '',
    this.photoImage = '',
    this.scheduledAt,
    this.pickedAt,
    this.weighedAt,
    this.completedAt,
    this.cancelledBy,
    this.beratFinal,
    this.nilaiFinal,
  });

  factory PermintaanData.empty() => PermintaanData(
    kode: '',
    lapak: '',
    status: StatusP.menunggu,
    hari: 0,
    jam: 0,
    barang: [],
  );

  double get kg => barang.fold(0.0, (a, b) => a + b.kg);
  int get nilai => barang.fold(0, (a, b) => a + (b.kg * b.harga).round());
  int get jenis => barang.where((b) => b.kg > 0).length;
  String get jadwal => '${_tanggalLabel(tanggal, hari)} · ${jamList[jam]}';
  bool get bisaDiubah =>
      status == StatusP.menunggu || status == StatusP.dijadwalkan;

  PermintaanData copy() => PermintaanData(
    id: id,
    userId: userId,
    collectorId: collectorId,
    kode: kode,
    lapak: lapak,
    status: status,
    hari: hari,
    jam: jam,
    barang: [for (final b in barang) b.copy()],
    alamat: alamat,
    catatan: catatan,
    alasan: alasan,
    photoImage: photoImage,
    scheduledAt: scheduledAt,
    pickedAt: pickedAt,
    weighedAt: weighedAt,
    completedAt: completedAt,
    cancelledBy: cancelledBy,
    tanggal: tanggal,
    addressData: Map<String, dynamic>.from(addressData),
    beratFinal: beratFinal,
    nilaiFinal: nilaiFinal,
  );

  factory PermintaanData.fromModel(TransaksiModel model) {
    final rawAddress = model.address;
    final address = [
      rawAddress['detail'],
      rawAddress['kelurahan'],
      rawAddress['kecamatan'],
    ].where((part) => part != null && part.toString().isNotEmpty).join(', ');
    final status = StatusP.values.firstWhere(
      (value) => value.name == model.status,
      orElse: () => StatusP.menunggu,
    );
    final date = DateTime.tryParse(model.pickupDate);
    final dayOffset = date == null
        ? 0
        : date.difference(DateTime.now()).inDays.clamp(0, 4).toInt();
    final slot = jamList.indexOf(model.timeSlot);
    final items = model.items
        .map(
          (item) => BarangData(
            item['emoji']?.toString() ?? '♻️',
            item['name']?.toString() ?? '',
            int.tryParse(item['price']?.toString() ?? '') ?? 0,
            double.tryParse(item['weight_kg']?.toString() ?? '') ?? 0,
            materialId: int.tryParse(item['material_id']?.toString() ?? ''),
            actualKg: double.tryParse(item['actual_kg']?.toString() ?? ''),
          ),
        )
        .toList();
    return PermintaanData(
      id: model.id,
      userId: model.userId,
      collectorId: model.collectorId,
      kode: model.code,
      lapak: model.collectorName,
      status: status,
      hari: dayOffset,
      jam: slot < 0 ? 0 : slot,
      barang: items,
      alamat: address,
      catatan: model.notes,
      alasan: model.cancelReason,
      tanggal: model.pickupDate,
      addressData: Map<String, dynamic>.from(model.address),
      beratFinal: model.finalWeight,
      nilaiFinal: model.finalTotal,
      photoImage: model.photoImage,
      scheduledAt: model.scheduledAt,
      pickedAt: model.pickedAt,
      weighedAt: model.weighedAt,
      completedAt: model.completedAt,
      cancelledBy: model.cancelledBy,
    );
  }

  TransaksiModel toModel() {
    final date =
        DateTime.tryParse(tanggal) ??
        DateTime.now().add(Duration(days: hari + 1));
    final dateOnly = formatPickupDate(date);
    final itemMaps = barang
        .where((item) => item.kg > 0)
        .map(
          (item) => {
            'name': item.nama,
            'emoji': item.emoji,
            'material_id': item.materialId,
            'price': item.harga,
            'weight_kg': item.kg,
            'actual_kg': item.actualKg,
          },
        )
        .toList();
    return TransaksiModel(
      id: id,
      code: kode,
      userId: userId,
      collectorId: collectorId,
      collectorName: lapak,
      status: status.name,
      pickupDate: dateOnly,
      timeSlot: jamList[jam],
      address: addressData.isEmpty ? {'detail': alamat} : addressData,
      notes: catatan,
      cancelReason: alasan,
      items: itemMaps,
      estimatedWeight: kg.toDouble(),
      estimatedTotal: nilai,
      finalWeight: beratFinal,
      finalTotal: nilaiFinal,
      photoImage: photoImage,
      scheduledAt: scheduledAt,
      pickedAt: pickedAt,
      weighedAt: weighedAt,
      completedAt: completedAt,
      cancelledBy: cancelledBy,
    );
  }
}

String _tanggalLabel(String value, int fallbackIndex) {
  return pickupDateLabel(
    DateTime.tryParse(value) ??
        DateTime.now().add(Duration(days: fallbackIndex)),
  );
}

const jamList = ['07.00–09.00', '09.00–11.00', '13.00–15.00', '15.00–17.00'];

(String, Tone) statusInfo(StatusP s) => switch (s) {
  StatusP.menunggu => ('Menunggu Respons', Tone.orange),
  StatusP.dijadwalkan => ('Dijadwalkan', Tone.sky),
  StatusP.dijemput => ('Sedang Dijemput', Tone.sky),
  StatusP.ditimbang => ('Menunggu Konfirmasi', Tone.violet),
  StatusP.selesai => ('Selesai', Tone.merk),
  StatusP.dibatalkan => ('Dibatalkan', Tone.slate),
};

// ═══════════════════════════ READ: Daftar Permintaan ═══════════════════════════

class PermintaanListScreen extends StatefulWidget {
  const PermintaanListScreen({super.key});

  @override
  State<PermintaanListScreen> createState() => _PermintaanListScreenState();
}

class _PermintaanListScreenState extends State<PermintaanListScreen> {
  int _tab = 0;
  final _data = <PermintaanData>[];
  final _disputes = <int, SengketaModel>{};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _muat();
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
      final disputedRequests = items
          .where(
            (item) =>
                item.id != null &&
                (item.status == 'ditimbang' || item.status == 'selesai'),
          )
          .toList();
      final disputeLists = await Future.wait(
        disputedRequests.map(
          (item) => DatabaseService.instance.getSengketaForRequest(item.id!),
        ),
      );
      final disputes = <int, SengketaModel>{};
      for (var index = 0; index < disputedRequests.length; index++) {
        final rows = disputeLists[index];
        if (rows.isNotEmpty) {
          disputes[disputedRequests[index].id!] = rows.first;
        }
      }
      if (!mounted) return;
      setState(() {
        _data
          ..clear()
          ..addAll(items.map(PermintaanData.fromModel));
        _disputes
          ..clear()
          ..addAll(disputes);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      toast(context, 'Gagal memuat permintaan: $error');
    }
  }

  List<PermintaanData> get _aktif => _data
      .where(
        (p) => p.status != StatusP.selesai && p.status != StatusP.dibatalkan,
      )
      .toList();
  List<PermintaanData> get _selesai =>
      _data.where((p) => p.status == StatusP.selesai).toList();
  List<PermintaanData> get _batal =>
      _data.where((p) => p.status == StatusP.dibatalkan).toList();

  Future<void> _buka(PermintaanData p) async {
    final r = await Navigator.pushNamed(
      context,
      R.wPermintaanDetail,
      arguments: p,
    );
    if (!mounted) return;
    if (r == 'hapus') {
      toast(context, '${p.kode} dihapus dari riwayat');
    }
    await _muat();
  }

  Future<void> _hapus(PermintaanData p) async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus ${p.kode}?',
      message:
          'Permintaan yang dibatalkan akan dihapus permanen '
          'dari riwayatmu.',
    );
    if (!ok || !mounted) return;
    if (p.id == null) {
      toast(context, 'ID permintaan tidak tersedia');
      return;
    }
    try {
      await DatabaseService.instance.deleteTransaksi(p.id!);
      if (!mounted) return;
      setState(() => _data.remove(p));
      toast(context, '${p.kode} dihapus dari riwayat');
    } catch (error) {
      if (mounted) toast(context, 'Gagal menghapus permintaan: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final lists = [_aktif, _selesai, _batal];
    final shown = lists[_tab];
    return Scaffold(
      appBar: panelBar(
        'Permintaan Saya',
        'Riwayat & status penjemputan',
        notif: false,
      ),
      bottomNavigationBar: wargaNav(context, 2),
      body: RefreshIndicator(
        onRefresh: _muat,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FilterChips(
              items: [
                'Aktif (${_aktif.length})',
                'Selesai (${_selesai.length})',
                'Dibatalkan (${_batal.length})',
              ],
              selected: _tab,
              onSelected: (i) => setState(() => _tab = i),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (shown.isEmpty)
              EmptyState(
                icon: LucideIcons.inbox,
                title: 'Belum ada permintaan',
                subtitle: _tab == 0
                    ? 'Ajukan penjemputan pertamamu sekarang.'
                    : 'Permintaan akan muncul di sini.',
              ),
            for (final p in shown) ...[
              _Card(
                p,
                sengketa: p.id == null ? null : _disputes[p.id],
                onTap: () => _buka(p),
                onHapus: p.status == StatusP.dibatalkan
                    ? () => _hapus(p)
                    : null,
              ),
              const SizedBox(height: 12),
            ],
            if (_tab == 0) ...[
              const SizedBox(height: 4),
              OutlineButton(
                label: 'Ajukan Penjemputan Baru',
                icon: LucideIcons.plus,
                color: AppColors.merk700,
                onTap: () => Navigator.pushNamed(context, R.a1),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final PermintaanData p;
  final SengketaModel? sengketa;
  final VoidCallback onTap;
  final VoidCallback? onHapus;
  const _Card(
    this.p, {
    required this.sengketa,
    required this.onTap,
    this.onHapus,
  });

  @override
  Widget build(BuildContext context) {
    final (label, tone) = statusInfo(p.status);
    final batal = p.status == StatusP.dibatalkan;
    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  p.kode,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.label.copyWith(color: AppColors.slate500),
                ),
              ),
              const SizedBox(width: 8),
              StatusPill(label, tone: tone),
            ],
          ),
          if (sengketa != null) ...[
            const SizedBox(height: 10),
            SengketaStatusInfo(sengketa: sengketa!),
          ],
          const SizedBox(height: 10),
          Text(p.lapak, style: T.bodyBold),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                LucideIcons.calendar,
                size: 14,
                color: AppColors.slate500,
              ),
              const SizedBox(width: 6),
              Text(p.jadwal, style: T.s),
            ],
          ),
          if (batal && p.alasan.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Alasan: ${p.alasan}',
              style: T.s.copyWith(color: AppColors.rose600),
            ),
          ],
          const SizedBox(height: 10),
          const Sep(),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${p.jenis} jenis · ±${p.kg} kg',
                  style: T.s.copyWith(color: AppColors.slate600),
                ),
              ),
              if (onHapus != null)
                RowAction(LucideIcons.trash2, danger: true, onTap: onHapus!)
              else
                Text(
                  '± ${rupiah(p.nilai)}',
                  style: T.bodyBold.copyWith(
                    color: batal ? AppColors.slate400 : AppColors.nilai700,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════ READ: Detail Permintaan ═══════════════════════════

class PermintaanDetailScreen extends StatefulWidget {
  const PermintaanDetailScreen({super.key});

  @override
  State<PermintaanDetailScreen> createState() => _PermintaanDetailState();
}

class _PermintaanDetailState extends State<PermintaanDetailScreen> {
  late PermintaanData p;
  bool _init = false;
  bool _saving = false;
  SengketaModel? _sengketa;
  bool _showDisputeForm = false;
  String? _disputeError;
  final _disputeController = TextEditingController();
  final _disputeFocusNode = FocusNode();
  final _detailScrollController = ScrollController();

  static const _alasan = [
    'Jadwal tidak cocok',
    'Barang sudah dijual',
    'Salah input barang',
    'Lainnya',
  ];

  @override
  void dispose() {
    _disputeController.dispose();
    _disputeFocusNode.dispose();
    _detailScrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    p =
        (ModalRoute.of(context)?.settings.arguments as PermintaanData?) ??
        PermintaanData.empty();
    if (p.id != null) _muatSengketa(p.id!);
  }

  Future<void> _muatSengketa(int requestId) async {
    try {
      final disputes = await DatabaseService.instance.getSengketaForRequest(
        requestId,
      );
      if (mounted) setState(() => _sengketa = disputes.firstOrNull);
    } catch (error) {
      if (mounted) toast(context, 'Gagal memuat status sengketa: $error');
    }
  }

  Future<void> _edit() async {
    final r = await Navigator.pushNamed(
      context,
      R.wPermintaanEdit,
      arguments: p.copy(),
    );
    if (r is PermintaanData && mounted) {
      if (p.id == null) {
        toast(context, 'ID permintaan tidak tersedia');
        return;
      }
      try {
        final edited = r.toModel();
        final saved = await DatabaseService.instance.editPickupRequest(
          p.id!,
          items: edited.items,
          pickupDate: edited.pickupDate,
          timeSlot: edited.timeSlot,
          notes: edited.notes,
        );
        if (!mounted) return;
        setState(() => p = PermintaanData.fromModel(saved));
        toast(context, 'Perubahan ${p.kode} disimpan');
      } catch (error) {
        if (mounted) toast(context, 'Gagal menyimpan perubahan: $error');
      }
    }
  }

  Future<void> _batalkan() async {
    var pilih = 0;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppColors.putih,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.slate200,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text('Batalkan ${p.kode}?', style: T.m),
                const SizedBox(height: 4),
                Text(
                  'Pengepul akan diberi tahu. Pilih alasan pembatalan:',
                  style: T.s,
                ),
                const SizedBox(height: 12),
                for (int i = 0; i < _alasan.length; i++)
                  InkWell(
                    onTap: () => setSheet(() => pilih = i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: i == pilih
                                    ? AppColors.rose600
                                    : AppColors.slate300,
                                width: i == pilih ? 6 : 1.5,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(_alasan[i], style: T.body),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlineButton(
                        label: 'Kembali',
                        onTap: () => Navigator.pop(ctx, false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: PrimaryButton(
                        label: 'Batalkan',
                        color: AppColors.rose600,
                        onTap: () => Navigator.pop(ctx, true),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    if (p.id == null) {
      toast(context, 'ID permintaan tidak tersedia');
      return;
    }
    try {
      final saved = await DatabaseService.instance.pickupAction(
        p.id!,
        'cancel',
        body: {'reason': _alasan[pilih]},
      );
      if (!mounted) return;
      setState(() => p = PermintaanData.fromModel(saved));
      toast(context, '${p.kode} dibatalkan');
    } catch (error) {
      if (mounted) toast(context, 'Gagal membatalkan permintaan: $error');
    }
  }

  Future<void> _hapus() async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus ${p.kode}?',
      message: 'Permintaan akan dihapus permanen dari riwayatmu.',
    );
    if (!ok || !mounted) return;
    if (p.id == null) {
      toast(context, 'ID permintaan tidak tersedia');
      return;
    }
    try {
      await DatabaseService.instance.deleteTransaksi(p.id!);
      if (mounted) Navigator.pop(context, 'hapus');
    } catch (error) {
      if (mounted) toast(context, 'Gagal menghapus permintaan: $error');
    }
  }

  Future<void> _konfirmasiHasil() async {
    if (_saving) return;
    if (p.id == null) {
      toast(context, 'ID permintaan tidak tersedia');
      return;
    }
    setState(() => _saving = true);
    try {
      final saved = await DatabaseService.instance.pickupAction(
        p.id!,
        'confirm',
      );
      if (!mounted) return;
      setState(() => p = PermintaanData.fromModel(saved));
      toast(context, 'Hasil timbang dikonfirmasi');
    } catch (error) {
      if (mounted) toast(context, 'Gagal mengonfirmasi hasil: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _bukaFormSengketa() {
    setState(() {
      _disputeController.clear();
      _disputeError = null;
      _showDisputeForm = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_detailScrollController.hasClients) return;
      _detailScrollController.animateTo(
        _detailScrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  void _tutupFormSengketa() {
    _disputeFocusNode.unfocus();
    setState(() {
      _disputeController.clear();
      _disputeError = null;
      _showDisputeForm = false;
    });
  }

  Future<void> _ajukanSengketa() async {
    if (_saving) return;
    if (p.id == null) {
      toast(context, 'ID permintaan tidak tersedia');
      return;
    }
    final complaint = _disputeController.text.trim();
    if (complaint.isEmpty) {
      setState(() => _disputeError = 'Keterangan wajib diisi');
      return;
    }
    setState(() => _saving = true);
    try {
      final created = await DatabaseService.instance.disputePickup(
        p.id!,
        complaint,
      );
      if (!mounted) return;
      _disputeFocusNode.unfocus();
      setState(() {
        _sengketa = created;
        _disputeController.clear();
        _disputeError = null;
        _showDisputeForm = false;
      });
      toast(context, 'Sengketa berhasil diajukan');
    } catch (error) {
      if (mounted) toast(context, 'Gagal mengajukan sengketa: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (label, tone) = statusInfo(p.status);
    final batal = p.status == StatusP.dibatalkan;
    final step = pickupTrackerStep(p.status.name);
    return Scaffold(
      appBar: subBar(p.kode, p.lapak),
      body: ListView(
        controller: _detailScrollController,
        padding: const EdgeInsets.all(16),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text('Status permintaan', style: T.bodyBold),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(label, tone: tone),
                  ],
                ),
                const SizedBox(height: 16),
                if (batal)
                  InfoBox(
                    icon: LucideIcons.circleX,
                    title: 'Permintaan dibatalkan',
                    text:
                        'Dibatalkan oleh ${_pembatalOleh(p.cancelledBy)}. '
                        'Alasan: ${p.alasan.isEmpty ? '-' : p.alasan}',
                    bg: AppColors.rose50,
                    fg: AppColors.rose600,
                    textColor: AppColors.slate600,
                  )
                else
                  StatusTracker(
                    current: step ?? 1,
                    activeColor: AppColors.merk600,
                  ),
              ],
            ),
          ),
          if (_sengketa != null) ...[
            const SizedBox(height: 12),
            SengketaStatusInfo(sengketa: _sengketa!, includeComplaint: true),
          ],
          const SizedBox(height: 12),
          // Barang
          AppCard(
            child: Column(
              children: [
                Row(
                  children: [
                    const IconBox(LucideIcons.package),
                    const SizedBox(width: 10),
                    Expanded(child: Text('Barang', style: T.bodyBold)),
                    Text('Harga dikunci', style: T.s),
                  ],
                ),
                for (final b in p.barang.where((b) => b.kg > 0)) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      EmojiTile(b.emoji, size: 36),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(b.nama, style: T.bodyBold),
                            Text(
                              b.actualKg == null
                                  ? 'est. ${b.kg} kg · × ${rupiah(b.harga)}'
                                  : 'est. ${b.kg.toStringAsFixed(1)} kg → '
                                        '${b.actualKg!.toStringAsFixed(1)} kg · '
                                        '× ${rupiah(b.harga)}',
                              style: T.s,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      Text(rupiah((b.kg * b.harga).round()), style: T.bodyBold),
                    ],
                  ),
                  if (b.actualKg != null)
                    WeightWarningBanner(
                      name: b.nama,
                      estimatedKg: b.kg,
                      actualKg: b.actualKg!,
                    ),
                ],
                const SizedBox(height: 12),
                const Sep(),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${p.beratFinal == null ? 'Estimasi' : 'Hasil timbang'} · ${p.beratFinal ?? p.kg} kg',
                      style: T.body.copyWith(color: AppColors.slate600),
                    ),
                    Text(
                      '${p.beratFinal == null ? '± ' : ''}${rupiah(p.nilaiFinal ?? p.nilai)}',
                      style: T.l.copyWith(color: AppColors.nilai700),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Jadwal & alamat
          AppCard(
            child: Column(
              children: [
                _InfoRow(LucideIcons.calendar, 'Jadwal jemput', p.jadwal),
                const SizedBox(height: 12),
                _InfoRow(LucideIcons.mapPin, 'Alamat', p.alamat),
                const SizedBox(height: 12),
                _InfoRow(
                  LucideIcons.stickyNote,
                  'Catatan',
                  p.catatan.isEmpty ? '-' : p.catatan,
                ),
              ],
            ),
          ),
          if (p.status == StatusP.ditimbang) ...[
            const SizedBox(height: 12),
            Visibility(
              visible: _showDisputeForm,
              maintainState: true,
              child: AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Ajukan sengketa', style: T.bodyBold),
                    const SizedBox(height: 8),
                    Text(
                      'Jelaskan masalah pada hasil timbang atau transaksi ini.',
                      style: T.s,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _disputeController,
                      focusNode: _disputeFocusNode,
                      minLines: 2,
                      maxLines: 4,
                      onChanged: (value) {
                        if (_disputeError != null && value.trim().isNotEmpty) {
                          setState(() => _disputeError = null);
                        }
                      },
                      decoration: InputDecoration(
                        labelText: 'Jelaskan masalah',
                        alignLabelWithHint: true,
                        errorText: _disputeError,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlineButton(
                            label: 'Batal',
                            onTap: _saving ? null : _tutupFormSengketa,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: PrimaryButton(
                            label: _saving ? 'Mengirim...' : 'Kirim Sengketa',
                            color: AppColors.rose600,
                            onTap: _saving ? null : _ajukanSengketa,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (p.bisaDiubah) ...[
            const SizedBox(height: 12),
            const InfoBox(
              icon: LucideIcons.info,
              text:
                  'Permintaan masih bisa diubah atau dibatalkan sampai '
                  'pengepul berangkat menjemput.',
              bg: AppColors.sky50,
              fg: AppColors.sky700,
            ),
          ],
        ],
      ),
      bottomNavigationBar: p.status == StatusP.ditimbang
          ? _showDisputeForm
                ? null
                : BottomActions(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PrimaryButton(
                          label: _saving
                              ? 'Menyimpan...'
                              : 'Konfirmasi Hasil Timbang',
                          onTap: _saving ? null : _konfirmasiHasil,
                        ),
                        const SizedBox(height: 8),
                        OutlineButton(
                          label: 'Ajukan Sengketa',
                          color: AppColors.rose600,
                          onTap: _saving ? null : _bukaFormSengketa,
                        ),
                      ],
                    ),
                  )
          : p.bisaDiubah
          ? BottomActions(
              child: Row(
                children: [
                  Expanded(
                    child: OutlineButton(
                      label: 'Batalkan',
                      color: AppColors.rose600,
                      onTap: _batalkan,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: PrimaryButton(
                      label: 'Edit Permintaan',
                      icon: LucideIcons.pencil,
                      onTap: _edit,
                    ),
                  ),
                ],
              ),
            )
          : batal
          ? BottomActions(
              child: OutlineButton(
                label: 'Hapus dari Riwayat',
                icon: LucideIcons.trash2,
                color: AppColors.rose600,
                onTap: _hapus,
              ),
            )
          : null,
    );
  }

  String _pembatalOleh(String? actor) => switch (actor) {
    'warga' => 'warga',
    'pengepul' => 'pengepul',
    'sistem' => 'sistem',
    _ => 'pihak yang tidak diketahui',
  };
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _InfoRow(this.icon, this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppColors.merk600),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: T.s),
              Text(value, style: T.bodyBold),
            ],
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════ UPDATE: Edit Permintaan ═══════════════════════════

class PermintaanEditScreen extends StatefulWidget {
  const PermintaanEditScreen({super.key});

  @override
  State<PermintaanEditScreen> createState() => _PermintaanEditState();
}

class _PermintaanEditState extends State<PermintaanEditScreen> {
  late PermintaanData p;
  late DateTime _tanggalTerpilih;
  late final TextEditingController _catatan;
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    p =
        (ModalRoute.of(context)?.settings.arguments as PermintaanData?) ??
        PermintaanData.empty();
    final savedDate = DateTime.tryParse(p.tanggal) ?? DateTime.now();
    _tanggalTerpilih = DateTime(savedDate.year, savedDate.month, savedDate.day);
    _catatan = TextEditingController(text: p.catatan);
  }

  @override
  void dispose() {
    _catatan.dispose();
    super.dispose();
  }

  void _simpan() {
    if (p.kg == 0) {
      toast(context, 'Isi minimal 1 kg barang');
      return;
    }
    p.tanggal = formatPickupDate(_tanggalTerpilih);
    p.catatan = _catatan.text.trim();
    Navigator.pop(context, p);
  }

  @override
  Widget build(BuildContext context) {
    final tanggalJemput = buildPickupDateOptions(
      now: DateTime.now(),
      selectedDate: _tanggalTerpilih,
    );
    return Scaffold(
      appBar: subBar('Edit Permintaan', p.kode),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.merk50,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(
                  LucideIcons.store,
                  size: 16,
                  color: AppColors.merk700,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    p.lapak,
                    style: T.label.copyWith(color: AppColors.merk800),
                  ),
                ),
                const Icon(
                  LucideIcons.lock,
                  size: 14,
                  color: AppColors.merk700,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('Barang', style: T.m),
          const SizedBox(height: 4),
          Text(
            'Harga per kg tetap mengikuti harga saat permintaan dibuat.',
            style: T.s,
          ),
          const SizedBox(height: 12),
          for (final b in p.barang) ...[
            QtyItemRow(
              emoji: b.emoji,
              name: b.nama,
              price: b.harga,
              qty: b.kg.round(),
              onChanged: (v) => setState(() => b.kg = v.toDouble()),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 6),
          const FieldLabel('Tanggal jemput'),
          const SizedBox(height: 8),
          PickupDatePicker(
            dates: tanggalJemput,
            selectedDate: _tanggalTerpilih,
            onSelected: (date) => setState(() {
              _tanggalTerpilih = date;
              p.hari = tanggalJemput.indexWhere(
                (option) => option.date == date,
              );
            }),
          ),
          const SizedBox(height: 16),
          const FieldLabel('Rentang waktu'),
          const SizedBox(height: 8),
          ChoicePills(
            items: jamList,
            selected: p.jam,
            onSelected: (i) => setState(() => p.jam = i),
          ),
          const SizedBox(height: 16),
          LabeledField(
            'Catatan untuk pengepul (opsional)',
            AppTextField(
              hint: 'Contoh: barang di garasi, bel rusak',
              controller: _catatan,
              maxLines: 2,
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomActions(
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Estimasi · ${p.kg} kg', style: T.s),
                  Text(
                    rupiah(p.nilai),
                    style: T.l.copyWith(color: AppColors.nilai700),
                  ),
                ],
              ),
            ),
            PrimaryButton(label: 'Simpan', expand: false, onTap: _simpan),
          ],
        ),
      ),
    );
  }
}
