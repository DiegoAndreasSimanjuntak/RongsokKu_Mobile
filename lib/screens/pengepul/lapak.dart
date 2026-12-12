import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../routes.dart';
import '../../theme.dart';
import '../../widgets.dart';
import '../../models/harga_pengepul_model.dart';
import '../../models/pengepul_model.dart';
import '../../services/database_service.dart';
import '../admin/harga.dart' show JenisData, kategoriList;

// CRUD Anggota 2 — Pengepul (lapak, harga beli, dan top-up).
//   Create : Registrasi lapak (publik/daftar.dart) · Tambah harga beli
//   Read   : Profil lapak & daftar harga beli
//   Update : Edit profil lapak · Edit harga beli · Buka/tutup lapak
//   Delete : Hapus harga beli · Hapus lapak

/// Data profil lapak (hanya untuk tampilan).
class LapakData {
  int? id;
  int userId;
  bool verified;
  String nama, pemilik, wa, alamat, kecamatan, jamBuka, jamTutup, reviewNote;
  String shopImage;
  String ktpImage;
  File? shopImageFile;
  File? ktpImageFile;
  List<String> jenis;
  LapakData({
    this.id,
    this.userId = 0,
    this.verified = false,
    required this.nama,
    required this.pemilik,
    required this.wa,
    required this.alamat,
    required this.kecamatan,
    required this.jamBuka,
    required this.jamTutup,
    required this.jenis,
    this.reviewNote = '',
    this.shopImage = '',
    this.ktpImage = '',
    this.shopImageFile,
    this.ktpImageFile,
  });
  LapakData copy() => LapakData(
    id: id,
    userId: userId,
    verified: verified,
    nama: nama,
    pemilik: pemilik,
    wa: wa,
    alamat: alamat,
    kecamatan: kecamatan,
    jamBuka: jamBuka,
    jamTutup: jamTutup,
    jenis: [...jenis],
    reviewNote: reviewNote,
    shopImage: shopImage,
    ktpImage: ktpImage,
    shopImageFile: shopImageFile,
    ktpImageFile: ktpImageFile,
  );

  factory LapakData.fromModel(PengepulModel item) => LapakData(
    id: item.id,
    userId: item.userId,
    verified: item.isVerified,
    nama: item.name,
    pemilik: item.owner,
    wa: item.phone,
    alamat: item.address,
    kecamatan: item.district,
    jamBuka: item.openTime,
    jamTutup: item.closeTime,
    jenis: item.acceptedCategories,
    reviewNote: item.reviewNote,
    shopImage: item.shopImage,
    ktpImage: item.ktpImage,
  );

  PengepulModel toModel({
    bool? isOpen,
    String? savedShopImage,
    String? savedKtpImage,
    String? updatedReviewNote,
  }) => PengepulModel(
    id: id,
    userId: userId,
    name: nama,
    owner: pemilik,
    phone: wa,
    address: alamat,
    district: kecamatan,
    openTime: jamBuka,
    closeTime: jamTutup,
    acceptedCategories: jenis,
    isOpen: isOpen ?? true,
    isVerified: verified,
    reviewNote: updatedReviewNote ?? reviewNote,
    ktpImage: savedKtpImage ?? ktpImage,
    shopImage: savedShopImage ?? shopImage,
  );
}

/// Harga beli lapak untuk satu jenis rongsok.
class HargaBeliData {
  final int? id;
  final int? materialId;
  final JenisData jenis;
  int harga;
  HargaBeliData(this.jenis, this.harga, {this.id, this.materialId});
}

/// Status harga lapak dibanding indeks pasar.
(String, Color) bandingIndeks(int harga, int indeks) {
  if (harga > indeks) return ('▲ di atas indeks', AppColors.merk600);
  if (harga < indeks) return ('▼ di bawah indeks', AppColors.rose600);
  return ('sesuai indeks', AppColors.slate500);
}

// ═════════════════════════════ READ: Profil Lapak ═════════════════════════════

class LapakScreen extends StatefulWidget {
  const LapakScreen({super.key});

  @override
  State<LapakScreen> createState() => _LapakScreenState();
}

class _LapakScreenState extends State<LapakScreen> {
  late LapakData _lapak;
  final _harga = <HargaBeliData>[];
  List<JenisData> _materials = [];
  bool _buka = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _lapak = LapakData(
      nama: '',
      pemilik: '',
      wa: '',
      alamat: '',
      kecamatan: '',
      jamBuka: '',
      jamTutup: '',
      jenis: [],
    );
    _muat();
  }

  Future<void> _muat() async {
    final userId = DatabaseService.instance.currentUser?.id;
    if (userId == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final service = DatabaseService.instance;
      final profiles = await service.getPengepul(
        filters: {'user_id': '$userId'},
      );
      final materials = await service.getBarang();
      if (profiles.isEmpty) {
        throw const DatabaseException('Profil pengepul belum terdaftar.');
      }
      final profile = profiles.first;
      final prices = await service.getHargaPengepul(
        filters: {'collector_id': '${profile.id}'},
      );
      if (!mounted) return;
      setState(() {
        _lapak = LapakData.fromModel(profile);
        _buka = profile.isOpen;
        _materials = materials.map(JenisData.fromModel).toList();
        _harga
          ..clear()
          ..addAll(
            prices.map((price) {
              final item = materials.where((m) => m.id == price.materialId);
              if (item.isEmpty) return null;
              final jenis = JenisData.fromModel(item.first);
              return HargaBeliData(
                jenis,
                price.price,
                id: price.id,
                materialId: price.materialId,
              );
            }).whereType<HargaBeliData>(),
          );
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      toast(context, 'Gagal memuat profil lapak: $error');
    }
  }

  // "Lapak Hijau Karawang" → "HK" (kata generik dilewati).
  String get _inisial {
    final w = _lapak.nama
        .trim()
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty);
    final inti = w.where(
      (e) => !const {'lapak', 'pengepul'}.contains(e.toLowerCase()),
    );
    return (inti.isEmpty ? w : inti)
        .take(2)
        .map((e) => e[0].toUpperCase())
        .join();
  }

  Future<void> _editLapak() async {
    final r = await Navigator.pushNamed(
      context,
      R.lapakEdit,
      arguments: _lapak.copy(),
    );
    if (r is LapakData && mounted) {
      if (_lapak.id == null) {
        toast(context, 'Profil lapak belum memiliki ID di database');
        return;
      }
      try {
        final service = DatabaseService.instance;
        final savedKtpImage = r.ktpImageFile == null
            ? r.ktpImage
            : await service.uploadCollectorKtpImage(
                _lapak.id!,
                r.ktpImageFile!,
              );
        final savedShopImage = r.shopImageFile == null
            ? r.shopImage
            : await service.uploadCollectorShopImage(
                _lapak.id!,
                r.shopImageFile!,
              );
        final saved = await service.updatePengepul(
          _lapak.id!,
          r.toModel(
            isOpen: _buka,
            savedShopImage: savedShopImage,
            savedKtpImage: savedKtpImage,
            updatedReviewNote: _lapak.reviewNote.isNotEmpty ? '' : r.reviewNote,
          ),
        );
        if (_lapak.reviewNote.isNotEmpty) {
          final user = service.currentUser;
          if (user?.id != null) {
            service.currentUser = await service.updateUser(
              user!.id!,
              user.copyWith(status: 'pending'),
            );
          }
        }
        if (!mounted) return;
        setState(() => _lapak = LapakData.fromModel(saved));
        toast(context, 'Profil lapak diperbarui');
      } catch (error) {
        if (mounted) toast(context, 'Gagal memperbarui lapak: $error');
      }
    }
  }

  Future<void> _tambahHarga() async {
    final r = await Navigator.pushNamed(
      context,
      R.hargaBeli,
      arguments: _HargaArgs(
        null,
        _harga.map((h) => h.jenis.nama).toList(),
        _materials,
      ),
    );
    if (r is HargaBeliData && mounted) {
      if (_lapak.id == null || r.jenis.id == null) {
        toast(context, 'Lapak atau jenis barang belum tersimpan');
        return;
      }
      try {
        final saved = await DatabaseService.instance.createHargaPengepul(
          HargaPengepulModel(
            collectorId: _lapak.id!,
            materialId: r.jenis.id!,
            price: r.harga,
          ),
        );
        if (!mounted) return;
        setState(
          () => _harga.add(
            HargaBeliData(
              r.jenis,
              saved.price,
              id: saved.id,
              materialId: saved.materialId,
            ),
          ),
        );
        toast(context, 'Harga beli ${r.jenis.nama} ditambahkan');
      } catch (error) {
        if (mounted) toast(context, 'Gagal menambahkan harga beli: $error');
      }
    }
  }

  Future<void> _editHarga(HargaBeliData h) async {
    final r = await Navigator.pushNamed(
      context,
      R.hargaBeli,
      arguments: _HargaArgs(
        HargaBeliData(h.jenis, h.harga, id: h.id, materialId: h.materialId),
        const [],
        _materials,
      ),
    );
    if (!mounted) return;
    if (r == 'hapus') {
      await _hapusHarga(h, confirmed: true);
    } else if (r is HargaBeliData) {
      if (h.id == null || _lapak.id == null || r.jenis.id == null) {
        toast(context, 'ID harga beli tidak tersedia');
        return;
      }
      try {
        final saved = await DatabaseService.instance.updateHargaPengepul(
          h.id!,
          HargaPengepulModel(
            id: h.id,
            collectorId: _lapak.id!,
            materialId: r.jenis.id!,
            price: r.harga,
          ),
        );
        if (!mounted) return;
        setState(() => h.harga = saved.price);
        toast(context, 'Harga ${h.jenis.nama} jadi ${rupiah(r.harga)}/kg');
      } catch (error) {
        if (mounted) toast(context, 'Gagal memperbarui harga beli: $error');
      }
    }
  }

  Future<void> _hapusHarga(HargaBeliData h, {bool confirmed = false}) async {
    if (!confirmed) {
      final ok = await confirmDialog(
        context,
        title: 'Hapus harga ${h.jenis.nama}?',
        message:
            'Warga tidak bisa lagi memilih ${h.jenis.nama} saat '
            'mengajukan penjemputan ke lapakmu.',
      );
      if (!ok || !mounted) return;
    }
    if (h.id == null) {
      toast(context, 'ID harga beli tidak tersedia');
      return;
    }
    try {
      await DatabaseService.instance.deleteHargaPengepul(h.id!);
      if (!mounted) return;
      setState(() => _harga.remove(h));
      toast(context, 'Harga beli ${h.jenis.nama} dihapus');
    } catch (error) {
      if (mounted) toast(context, 'Gagal menghapus harga beli: $error');
    }
  }

  Future<void> _toggleBuka(bool v) async {
    if (!v) {
      final ok = await confirmDialog(
        context,
        title: 'Tutup lapak sementara?',
        message:
            'Lapakmu tetap tampil di pencarian dengan label '
            '"Tutup sementara" dan tidak menerima permintaan baru.',
        confirm: 'Tutup',
        danger: false,
        icon: LucideIcons.store,
      );
      if (!ok) return;
    }
    if (!mounted) return;
    if (_lapak.id == null) {
      toast(context, 'Lapak belum tersimpan');
      return;
    }
    try {
      final updated = await DatabaseService.instance.updatePengepul(
        _lapak.id!,
        _lapak.toModel(isOpen: v),
      );
      if (!mounted) return;
      setState(() => _buka = updated.isOpen);
      toast(context, v ? 'Lapak dibuka kembali' : 'Lapak ditutup sementara');
    } catch (error) {
      if (mounted) toast(context, 'Gagal mengubah status lapak: $error');
    }
  }

  Future<void> _hapusLapak() async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus lapak?',
      message:
          'Lapak, harga beli, dan saldo deposit tidak bisa '
          'dikembalikan. Pastikan tidak ada permintaan yang masih berjalan.',
      confirm: 'Hapus Lapak',
    );
    if (!ok || !mounted) return;
    if (_lapak.id == null) {
      toast(context, 'Profil lapak tidak ditemukan');
      return;
    }
    try {
      await DatabaseService.instance.deletePengepul(_lapak.id!);
      if (!mounted) return;
      await DatabaseService.instance.logout();
      if (!mounted) return;
      toast(context, 'Lapak dihapus');
      Navigator.pushNamedAndRemoveUntil(context, R.beranda, (r) => false);
    } catch (error) {
      if (!mounted) return;
      toast(
        context,
        error is DatabaseException
            ? error.message
            : 'Gagal menghapus lapak: $error',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: subBar(
        'Profil Lapak',
        'Kelola data & harga beli',
        trailing: RowAction(LucideIcons.pencil, onTap: _editLapak),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
          // Identitas
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    InitialAvatar(_inisial, size: 52),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_lapak.nama, style: T.m),
                          const SizedBox(height: 4),
                          StatusPill(
                            _lapak.verified
                                ? 'Terverifikasi'
                                : _lapak.reviewNote.trim().isNotEmpty
                                ? 'Ditolak'
                                : 'Menunggu Verifikasi',
                            tone: _lapak.verified
                                ? Tone.merk
                                : _lapak.reviewNote.trim().isNotEmpty
                                ? Tone.rose
                                : Tone.orange,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Sep(),
                KeyValue('Pemilik', _lapak.pemilik),
                KeyValue('WhatsApp', _lapak.wa),
                KeyValue('Alamat', '${_lapak.alamat}, ${_lapak.kecamatan}'),
                KeyValue(
                  'Jam operasional',
                  '${_lapak.jamBuka}–${_lapak.jamTutup}',
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final j in _lapak.jenis)
                      Pill(
                        j,
                        bg: AppColors.slate100,
                        fg: AppColors.slate600,
                        fontSize: 10,
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (!_lapak.verified) ...[
            const SizedBox(height: 12),
            InfoBox(
              icon: LucideIcons.info,
              title: _lapak.reviewNote.trim().isNotEmpty
                  ? 'Pendaftaran perlu diperbaiki'
                  : 'Menunggu verifikasi admin',
              text: _lapak.reviewNote.trim().isNotEmpty
                  ? _lapak.reviewNote
                  : 'Perbarui profil bila diperlukan. Lapak belum dapat menerima permintaan sampai disetujui admin.',
              bg: _lapak.reviewNote.trim().isNotEmpty
                  ? AppColors.rose50
                  : AppColors.orange50,
              fg: _lapak.reviewNote.trim().isNotEmpty
                  ? AppColors.rose700
                  : AppColors.orange700,
            ),
          ] else ...[
            const SizedBox(height: 12),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: SwitchRow(
                title: _buka ? 'Lapak buka' : 'Tutup sementara',
                subtitle: _buka
                    ? 'Menerima permintaan penjemputan'
                    : 'Tidak menerima permintaan baru',
                value: _buka,
                onChanged: _toggleBuka,
              ),
            ),
            const SizedBox(height: 16),
            SectionHeader(
              'Harga Beli per kg',
              action: '+ Tambah',
              onAction: _tambahHarga,
            ),
            const SizedBox(height: 12),
            if (_harga.isEmpty)
              const EmptyState(
                icon: LucideIcons.tags,
                title: 'Belum ada harga beli',
                subtitle:
                    'Tambahkan jenis rongsok yang kamu beli\n'
                    'agar warga bisa mengajukan penjemputan.',
              )
            else
              AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (int i = 0; i < _harga.length; i++) ...[
                      if (i > 0) const Sep(),
                      _HargaRow(
                        _harga[i],
                        onEdit: () => _editHarga(_harga[i]),
                        onHapus: () => _hapusHarga(_harga[i]),
                      ),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 16),
            const SectionHeader('Zona Berbahaya'),
            const SizedBox(height: 12),
            AppCard(
              padding: EdgeInsets.zero,
              borderColor: AppColors.rose100,
              child: MenuTile(
                icon: LucideIcons.trash2,
                title: 'Hapus lapak',
                subtitle: 'Hapus permanen lapak & seluruh datanya',
                danger: true,
                onTap: _hapusLapak,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HargaRow extends StatelessWidget {
  final HargaBeliData h;
  final VoidCallback onEdit;
  final VoidCallback onHapus;
  const _HargaRow(this.h, {required this.onEdit, required this.onHapus});

  @override
  Widget build(BuildContext context) {
    final (note, color) = bandingIndeks(h.harga, h.jenis.indeks);
    return InkWell(
      onTap: onEdit,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            EmojiTile(h.jenis.emoji, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(h.jenis.nama, style: T.bodyBold),
                  Text('Indeks ${rupiah(h.jenis.indeks)}', style: T.s),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(rupiah(h.harga), style: T.bodyBold),
                Text(note, style: T.xs.copyWith(color: color)),
              ],
            ),
            const SizedBox(width: 10),
            RowAction(LucideIcons.trash2, danger: true, onTap: onHapus),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════ UPDATE: Edit Lapak ═══════════════════════════

class EditLapakScreen extends StatefulWidget {
  const EditLapakScreen({super.key});

  @override
  State<EditLapakScreen> createState() => _EditLapakScreenState();
}

class _EditLapakScreenState extends State<EditLapakScreen> {
  late LapakData _d;
  late final TextEditingController _nama,
      _pemilik,
      _wa,
      _alamat,
      _kec,
      _buka,
      _tutup;
  bool _init = false;
  File? _newShopImage;
  File? _newKtpImage;
  bool _pickingShopImage = false;
  bool _pickingKtpImage = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    _d =
        (ModalRoute.of(context)?.settings.arguments as LapakData?) ??
        LapakData(
          nama: '',
          pemilik: '',
          wa: '',
          alamat: '',
          kecamatan: '',
          jamBuka: '07.00',
          jamTutup: '17.00',
          jenis: [],
        );
    _nama = TextEditingController(text: _d.nama);
    _pemilik = TextEditingController(text: _d.pemilik);
    _wa = TextEditingController(text: _d.wa);
    _alamat = TextEditingController(text: _d.alamat);
    _kec = TextEditingController(text: _d.kecamatan);
    _buka = TextEditingController(text: _d.jamBuka);
    _tutup = TextEditingController(text: _d.jamTutup);
  }

  @override
  void dispose() {
    for (final c in [_nama, _pemilik, _wa, _alamat, _kec, _buka, _tutup]) {
      c.dispose();
    }
    super.dispose();
  }

  void _simpan() {
    if (_nama.text.trim().isEmpty || _alamat.text.trim().isEmpty) {
      toast(context, 'Nama lapak dan alamat wajib diisi');
      return;
    }
    if (_d.jenis.isEmpty) {
      toast(context, 'Pilih minimal satu jenis yang diterima');
      return;
    }
    Navigator.pop(
      context,
      LapakData(
        id: _d.id,
        userId: _d.userId,
        verified: _d.verified,
        nama: _nama.text.trim(),
        pemilik: _pemilik.text.trim(),
        wa: _wa.text.trim(),
        alamat: _alamat.text.trim(),
        kecamatan: _kec.text.trim(),
        jamBuka: _buka.text.trim(),
        jamTutup: _tutup.text.trim(),
        jenis: _d.jenis,
        reviewNote: _d.reviewNote,
        shopImage: _d.shopImage,
        ktpImage: _d.ktpImage,
        shopImageFile: _newShopImage,
        ktpImageFile: _newKtpImage,
      ),
    );
  }

  Future<void> _pilihFotoKtp() async {
    if (_pickingKtpImage) return;
    setState(() => _pickingKtpImage = true);
    try {
      final selected = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (selected == null || !mounted) return;
      final file = File(selected.path);
      final fileSize = await file.length();
      if (!mounted) return;
      if (fileSize > 5 * 1024 * 1024) {
        toast(context, 'Ukuran foto maksimal 5 MB');
        return;
      }
      setState(() => _newKtpImage = file);
    } on PlatformException catch (error) {
      if (mounted) toast(context, 'Gagal memilih foto: ${error.message}');
    } on FileSystemException catch (error) {
      if (mounted) toast(context, 'Gagal membaca foto: ${error.message}');
    } finally {
      if (mounted) setState(() => _pickingKtpImage = false);
    }
  }

  Future<void> _pilihFotoLapak() async {
    if (_pickingShopImage) return;
    setState(() => _pickingShopImage = true);
    try {
      final selected = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (selected == null || !mounted) return;
      final file = File(selected.path);
      final fileSize = await file.length();
      if (!mounted) return;
      if (fileSize > 5 * 1024 * 1024) {
        toast(context, 'Ukuran foto maksimal 5 MB');
        return;
      }
      setState(() => _newShopImage = file);
    } on PlatformException catch (error) {
      if (mounted) toast(context, 'Gagal memilih foto: ${error.message}');
    } on FileSystemException catch (error) {
      if (mounted) toast(context, 'Gagal membaca foto: ${error.message}');
    } finally {
      if (mounted) setState(() => _pickingShopImage = false);
    }
  }

  Widget _shopPhotoPlaceholder() => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      const Icon(LucideIcons.imagePlus, size: 28, color: AppColors.slate400),
      const SizedBox(height: 6),
      Text(
        'Pilih foto lapak',
        style: T.label.copyWith(color: AppColors.merk700),
      ),
    ],
  );

  Widget _ktpPhotoPlaceholder() => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      const Icon(LucideIcons.user, size: 28, color: AppColors.slate400),
      const SizedBox(height: 6),
      Text(
        'Pilih foto KTP pemilik',
        style: T.label.copyWith(color: AppColors.merk700),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: subBar('Edit Profil Lapak', _d.nama),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          InkWell(
            onTap: _pickingKtpImage ? null : _pilihFotoKtp,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              height: 150,
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: AppColors.slate100,
                borderRadius: BorderRadius.circular(16),
              ),
              child: _newKtpImage != null
                  ? Image.file(_newKtpImage!, fit: BoxFit.cover)
                  : _d.ktpImage.isNotEmpty && _d.id != null
                  ? Image.network(
                      DatabaseService.instance
                          .privateMediaUri('collector_ktp', _d.id!)
                          .toString(),
                      headers: DatabaseService.instance.privateMediaHeaders,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => _ktpPhotoPlaceholder(),
                    )
                  : _ktpPhotoPlaceholder(),
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(
              _pickingKtpImage
                  ? 'Memilih foto...'
                  : 'Foto KTP · Ketuk untuk memilih atau mengganti (maks. 5 MB)',
              style: T.xs.copyWith(color: AppColors.merk700),
            ),
          ),
          const SizedBox(height: 14),
          InkWell(
            onTap: _pickingShopImage ? null : _pilihFotoLapak,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              height: 150,
              width: double.infinity,
              decoration: BoxDecoration(
                color: AppColors.slate100,
                borderRadius: BorderRadius.circular(16),
              ),
              clipBehavior: Clip.antiAlias,
              child: _newShopImage != null
                  ? Image.file(_newShopImage!, fit: BoxFit.cover)
                  : _d.shopImage.isNotEmpty && _d.id != null
                  ? Image.network(
                      DatabaseService.instance
                          .privateMediaUri('collector_shop', _d.id!)
                          .toString(),
                      headers: DatabaseService.instance.privateMediaHeaders,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => _shopPhotoPlaceholder(),
                    )
                  : _shopPhotoPlaceholder(),
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(
              _pickingShopImage
                  ? 'Memilih foto...'
                  : 'Ketuk foto untuk memilih atau mengganti (maks. 5 MB)',
              style: T.xs.copyWith(color: AppColors.merk700),
            ),
          ),
          const SizedBox(height: 16),
          LabeledField(
            'Nama lapak',
            AppTextField(hint: 'Nama usaha', controller: _nama),
          ),
          const SizedBox(height: 16),
          LabeledField(
            'Nama pemilik',
            AppTextField(hint: 'Sesuai KTP', controller: _pemilik),
          ),
          const SizedBox(height: 16),
          LabeledField(
            'Nomor WhatsApp',
            AppTextField(
              hint: '08xxxxxxxxxx',
              controller: _wa,
              keyboardType: TextInputType.phone,
            ),
          ),
          const SizedBox(height: 16),
          LabeledField(
            'Alamat lapak',
            AppTextField(
              hint: 'Nama jalan & nomor',
              controller: _alamat,
              maxLines: 2,
            ),
          ),
          const SizedBox(height: 16),
          LabeledField(
            'Kecamatan',
            AppTextField(hint: 'Kecamatan', controller: _kec),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: LabeledField(
                  'Jam buka',
                  AppTextField(
                    hint: '07.00',
                    controller: _buka,
                    icon: LucideIcons.clock,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: LabeledField(
                  'Jam tutup',
                  AppTextField(
                    hint: '17.00',
                    controller: _tutup,
                    icon: LucideIcons.clock,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const FieldLabel('Jenis yang diterima'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in kategoriList)
                GestureDetector(
                  onTap: () => setState(
                    () => _d.jenis.contains(k)
                        ? _d.jenis.remove(k)
                        : _d.jenis.add(k),
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _d.jenis.contains(k)
                          ? AppColors.merk50
                          : AppColors.putih,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: _d.jenis.contains(k)
                            ? AppColors.merk500
                            : AppColors.slate200,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_d.jenis.contains(k)) ...[
                          const Icon(
                            LucideIcons.check,
                            size: 14,
                            color: AppColors.merk700,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          k,
                          style: T.label.copyWith(
                            color: _d.jenis.contains(k)
                                ? AppColors.merk700
                                : AppColors.slate600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: BottomActions(
        child: PrimaryButton(label: 'Simpan Perubahan', onTap: _simpan),
      ),
    );
  }
}

// ═════════════════ CREATE / UPDATE / DELETE: Form Harga Beli ═════════════════

class _HargaArgs {
  final HargaBeliData? edit;
  final List<String> sudahAda;
  final List<JenisData> materials;
  const _HargaArgs(this.edit, this.sudahAda, this.materials);
}

class HargaBeliFormScreen extends StatefulWidget {
  const HargaBeliFormScreen({super.key});

  @override
  State<HargaBeliFormScreen> createState() => _HargaBeliFormState();
}

class _HargaBeliFormState extends State<HargaBeliFormScreen> {
  HargaBeliData? _edit;
  late List<JenisData> _pilihan;
  int _pilih = 0;
  final _harga = TextEditingController();
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final args = ModalRoute.of(context)?.settings.arguments as _HargaArgs?;
    _edit = args?.edit;
    final ada = args?.sudahAda ?? const [];
    _pilihan = _edit != null
        ? [_edit!.jenis]
        : (args?.materials ?? []).where((j) => !ada.contains(j.nama)).toList();
    _harga.text = _edit != null
        ? '${_edit!.harga}'
        : (_pilihan.isEmpty ? '' : '${_pilihan.first.indeks}');
  }

  @override
  void dispose() {
    _harga.dispose();
    super.dispose();
  }

  int get _nilai =>
      int.tryParse(_harga.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  void _simpan() {
    if (_pilihan.isEmpty) return;
    if (_nilai <= 0) {
      toast(context, 'Isi harga beli lebih dari 0');
      return;
    }
    Navigator.pop(
      context,
      HargaBeliData(
        _pilihan[_pilih],
        _nilai,
        id: _edit?.id,
        materialId: _pilihan[_pilih].id,
      ),
    );
  }

  Future<void> _hapus() async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus harga ${_edit!.jenis.nama}?',
      message: 'Jenis ini tidak bisa dipilih warga untuk lapakmu.',
    );
    if (ok && mounted) Navigator.pop(context, 'hapus');
  }

  @override
  Widget build(BuildContext context) {
    final edit = _edit != null;
    if (_pilihan.isEmpty) {
      return Scaffold(
        appBar: subBar('Tambah Harga Beli', 'Semua jenis sudah ada'),
        body: const EmptyState(
          icon: LucideIcons.circleCheck,
          title: 'Semua jenis sudah punya harga',
          subtitle: 'Ubah harga dari daftar di Profil Lapak.',
        ),
      );
    }
    final j = _pilihan[_pilih];
    final (note, color) = bandingIndeks(_nilai, j.indeks);
    return Scaffold(
      appBar: subBar(
        edit ? 'Edit Harga Beli' : 'Tambah Harga Beli',
        edit ? j.nama : 'Pilih jenis & tentukan harga',
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const FieldLabel('Jenis rongsok'),
          const SizedBox(height: 8),
          if (edit)
            AppCard(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  EmojiTile(j.emoji, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(j.nama, style: T.bodyBold),
                        Text(j.kategori, style: T.s),
                      ],
                    ),
                  ),
                  const Icon(
                    LucideIcons.lock,
                    size: 16,
                    color: AppColors.slate400,
                  ),
                ],
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (int i = 0; i < _pilihan.length; i++)
                  GestureDetector(
                    onTap: () => setState(() {
                      _pilih = i;
                      _harga.text = '${_pilihan[i].indeks}';
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: i == _pilih
                            ? AppColors.merk600
                            : AppColors.putih,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: i == _pilih
                              ? AppColors.merk600
                              : AppColors.slate200,
                        ),
                      ),
                      child: Text(
                        '${_pilihan[i].emoji} ${_pilihan[i].nama}',
                        style: T.label.copyWith(
                          color: i == _pilih
                              ? AppColors.putih
                              : AppColors.slate600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 16),
          AppCard(
            color: AppColors.slate50,
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Row(
                  children: [
                    const IconBox(
                      LucideIcons.chartLine,
                      bg: AppColors.putih,
                      fg: AppColors.merk700,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text('Harga pasar ${j.nama}', style: T.bodyBold),
                    ),
                  ],
                ),
                KeyValue('Indeks RongsokKu', '${rupiah(j.indeks)}/kg'),
                KeyValue(
                  'Rentang acuan',
                  '${rupiah(j.min)} – ${rupiah(j.max)}',
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          LabeledField(
            'Harga beli lapakmu',
            AppTextField(
              hint: '0',
              prefix: 'Rp ',
              suffix: '/kg',
              controller: _harga,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(height: 8),
          if (_nilai > 0) Text(note, style: T.label.copyWith(color: color)),
          const SizedBox(height: 12),
          const InfoBox(
            icon: LucideIcons.info,
            text:
                'Harga dikunci saat warga mengirim permintaan. Menurunkan '
                'harga di lokasi akan menurunkan skor kepatuhan harga.',
          ),
        ],
      ),
      bottomNavigationBar: BottomActions(
        child: Row(
          children: [
            if (edit) ...[
              Expanded(
                child: OutlineButton(
                  label: 'Hapus',
                  color: AppColors.rose600,
                  onTap: _hapus,
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              flex: 2,
              child: PrimaryButton(
                label: edit ? 'Simpan Perubahan' : 'Simpan Harga',
                onTap: _simpan,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
