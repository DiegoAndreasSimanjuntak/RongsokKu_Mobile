import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../routes.dart';
import '../../theme.dart';
import '../../widgets.dart';
import '../../models/address_model.dart';
import '../../services/database_service.dart';
import 'shell.dart';

// CRUD Anggota 1 — Warga (profil, alamat, dan permintaan).
//   Create : Daftar akun (publik/daftar.dart) · Tambah alamat
//   Read   : Profil & daftar alamat
//   Update : Edit profil · Edit alamat · Jadikan alamat utama
//   Delete : Hapus alamat · Nonaktifkan akun

/// Data profil warga (hanya untuk tampilan).
class ProfilData {
  String nama, wa, email;
  String avatarImage;
  File? avatarFile;
  String oldPassword, newPassword;
  ProfilData(
    this.nama,
    this.wa,
    this.email, {
    this.avatarImage = '',
    this.avatarFile,
    this.oldPassword = '',
    this.newPassword = '',
  });
  ProfilData copy() => ProfilData(
    nama,
    wa,
    email,
    avatarImage: avatarImage,
    avatarFile: avatarFile,
  );
}

String? profilePasswordValidationError({
  required String oldPassword,
  required String newPassword,
  required String confirmation,
}) {
  if (newPassword.isEmpty) return null;
  if (newPassword.length < 8) return 'Kata sandi baru minimal 8 karakter.';
  if (oldPassword.isEmpty) return 'Kata sandi lama wajib diisi.';
  if (confirmation != newPassword) {
    return 'Konfirmasi kata sandi baru tidak sama.';
  }
  return null;
}

/// Data satu alamat penjemputan (hanya untuk tampilan).
class AlamatData {
  int? id;
  String label, detail, kelurahan, kecamatan, patokan;
  bool utama;
  AlamatData({
    this.id,
    required this.label,
    required this.detail,
    required this.kelurahan,
    required this.kecamatan,
    this.patokan = '',
    this.utama = false,
  });
  AlamatData copy() => AlamatData(
    id: id,
    label: label,
    detail: detail,
    kelurahan: kelurahan,
    kecamatan: kecamatan,
    patokan: patokan,
    utama: utama,
  );
}

/// Penanda hasil form "hapus".
const hapusResult = '__hapus__';

// ═════════════════════════════ READ: Profil ═════════════════════════════

class ProfilScreen extends StatefulWidget {
  const ProfilScreen({super.key});

  @override
  State<ProfilScreen> createState() => _ProfilScreenState();
}

class _ProfilScreenState extends State<ProfilScreen> {
  late ProfilData _profil;
  final _alamat = <AlamatData>[];
  bool _loading = true;
  bool _deactivating = false;

  @override
  void initState() {
    super.initState();
    final user = DatabaseService.instance.currentUser;
    _profil = ProfilData(
      user?.name ?? '',
      user?.phone ?? '',
      user?.email ?? '',
      avatarImage: user?.avatarImage ?? '',
    );
    _muat();
  }

  Future<void> _muat() async {
    final user = DatabaseService.instance.currentUser;
    if (user?.id == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final result = await DatabaseService.instance.getAddresses(
        filters: {'user_id': '${user!.id}'},
      );
      if (!mounted) return;
      setState(() {
        _alamat
          ..clear()
          ..addAll(result.map(_fromAddress));
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      toast(context, 'Gagal memuat alamat: $error');
    }
  }

  AlamatData _fromAddress(AddressModel address) => AlamatData(
    id: address.id,
    label: address.label,
    detail: address.detail,
    kelurahan: address.kelurahan,
    kecamatan: address.kecamatan,
    patokan: address.patokan,
    utama: address.isPrimary,
  );

  AddressModel _toAddress(AlamatData address, int userId) => AddressModel(
    id: address.id,
    userId: userId,
    label: address.label,
    detail: address.detail,
    kelurahan: address.kelurahan,
    kecamatan: address.kecamatan,
    patokan: address.patokan,
    isPrimary: address.utama,
  );

  String get _inisial => _profil.nama
      .trim()
      .split(RegExp(r'\s+'))
      .where((e) => e.isNotEmpty)
      .take(2)
      .map((e) => e[0].toUpperCase())
      .join();

  Future<void> _editProfil() async {
    final r = await Navigator.pushNamed(
      context,
      R.wProfilEdit,
      arguments: _profil.copy(),
    );
    final user = DatabaseService.instance.currentUser;
    if (r is ProfilData && user?.id != null) {
      try {
        final service = DatabaseService.instance;
        final avatarImage = r.avatarFile == null
            ? r.avatarImage
            : await service.uploadUserAvatar(user!.id!, r.avatarFile!);
        final saved = await service.updateUser(
          user!.id!,
          user.copyWith(
            name: r.nama,
            email: r.email,
            phone: r.wa,
            avatarImage: avatarImage,
          ),
          oldPassword: r.oldPassword,
          newPassword: r.newPassword,
        );
        if (!mounted) return;
        DatabaseService.instance.currentUser = saved;
        setState(() {
          _profil
            ..nama = saved.name
            ..wa = saved.phone
            ..email = saved.email
            ..avatarImage = saved.avatarImage;
        });
        toast(context, 'Profil berhasil diperbarui');
      } catch (error) {
        if (mounted) toast(context, 'Gagal memperbarui profil: $error');
      }
    }
  }

  Future<void> _tambahAlamat() async {
    final r = await Navigator.pushNamed(context, R.wAlamat);
    if (!mounted) return;
    final userId = DatabaseService.instance.currentUser?.id;
    if (r is AlamatData && userId != null) {
      try {
        final saved = await DatabaseService.instance.createAddress(
          _toAddress(r, userId),
        );
        if (!mounted) return;
        setState(() => _alamat.add(_fromAddress(saved)));
        toast(context, 'Alamat "${saved.label}" ditambahkan');
      } catch (error) {
        if (mounted) toast(context, 'Gagal menambahkan alamat: $error');
      }
    }
  }

  Future<void> _editAlamat(int i) async {
    final r = await Navigator.pushNamed(
      context,
      R.wAlamat,
      arguments: _alamat[i].copy(),
    );
    if (!mounted) return;
    if (r == hapusResult) {
      _hapus(i, tanya: false);
    } else if (r is AlamatData) {
      final userId = DatabaseService.instance.currentUser?.id;
      if (r.id == null || userId == null) {
        toast(context, 'Data alamat tidak memiliki ID yang valid');
        return;
      }
      try {
        final saved = await DatabaseService.instance.updateAddress(
          r.id!,
          _toAddress(r, userId),
        );
        if (!mounted) return;
        setState(() => _alamat[i] = _fromAddress(saved));
        toast(context, 'Alamat "${saved.label}" diperbarui');
      } catch (error) {
        if (mounted) toast(context, 'Gagal memperbarui alamat: $error');
      }
    }
  }

  Future<void> _hapus(int i, {bool tanya = true}) async {
    final a = _alamat[i];
    if (a.utama && _alamat.length > 1) {
      toast(
        context,
        'Alamat utama tidak bisa dihapus. Jadikan alamat lain sebagai utama terlebih dahulu.',
      );
      return;
    }
    if (tanya) {
      final ok = await confirmDialog(
        context,
        title: 'Hapus alamat "${a.label}"?',
        message:
            '${a.detail}, ${a.kelurahan}\n'
            'Alamat ini tidak bisa dipilih lagi saat mengajukan penjemputan.',
      );
      if (!ok || !mounted) return;
    }
    if (a.id == null) {
      toast(context, 'ID alamat tidak tersedia; data tidak dapat dihapus');
      return;
    }
    try {
      await DatabaseService.instance.deleteAddress(a.id!);
      if (!mounted) return;
      setState(() => _alamat.removeAt(i));
      toast(context, 'Alamat "${a.label}" dihapus');
    } catch (error) {
      if (!mounted) return;
      if (error is DatabaseException &&
          error.statusCode == 422 &&
          error.message.toLowerCase().contains('alamat utama')) {
        toast(
          context,
          'Alamat utama tidak bisa dihapus. Jadikan alamat lain sebagai utama terlebih dahulu.',
        );
      } else {
        toast(context, 'Gagal menghapus alamat: $error');
      }
    }
  }

  Future<void> _jadikanUtama(int i) async {
    final userId = DatabaseService.instance.currentUser?.id;
    if (userId == null || _alamat[i].id == null) {
      toast(context, 'Data alamat tidak memiliki ID yang valid');
      return;
    }
    try {
      final selected = _alamat[i].copy()..utama = true;
      final saved = await DatabaseService.instance.updateAddress(
        selected.id!,
        _toAddress(selected, userId),
      );
      if (!mounted) return;
      setState(() {
        for (var index = 0; index < _alamat.length; index++) {
          _alamat[index].utama = index == i;
        }
        _alamat[i] = _fromAddress(saved);
      });
      toast(context, '"${_alamat[i].label}" jadi alamat utama');
    } catch (error) {
      if (mounted) toast(context, 'Gagal mengubah alamat utama: $error');
    }
  }

  Future<void> _keluar() async {
    final confirmed = await confirmDialog(
      context,
      title: 'Keluar dari akun?',
      message: 'Kamu dapat masuk kembali kapan saja.',
      confirm: 'Keluar',
      icon: LucideIcons.logOut,
    );
    if (!confirmed || !mounted) return;
    await DatabaseService.instance.logout();
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, R.beranda, (route) => false);
  }

  Future<void> _nonaktifkan() async {
    if (_deactivating) return;
    final userId = DatabaseService.instance.currentUser?.id;
    if (userId == null) {
      toast(context, 'Sesi akun tidak tersedia. Silakan masuk lagi.');
      return;
    }

    final password = await showDialog<String>(
      context: context,
      builder: (_) => const _DeactivateAccountDialog(),
    );
    if (!mounted || password == null) return;
    final navigator = Navigator.of(context);
    setState(() => _deactivating = true);
    try {
      await DatabaseService.instance.deactivateUser(userId, password);
      if (!mounted) return;
      await DatabaseService.instance.logout();
      if (!mounted) return;
      navigator.pushNamedAndRemoveUntil(R.beranda, (route) => false);
      toast(navigator.context, 'Akun dinonaktifkan');
    } catch (error) {
      if (mounted) toast(context, 'Gagal menonaktifkan akun: $error');
    } finally {
      if (mounted) setState(() => _deactivating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: panelBar('Akun Saya', 'Profil & alamat penjemputan'),
      bottomNavigationBar: wargaNav(context, 4),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_deactivating) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 12),
          ],
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
          // Kartu profil
          AppCard(
            child: Row(
              children: [
                _ProfilAvatar(
                  initials: _inisial,
                  size: 52,
                  image: _profil.avatarImage,
                  userId: DatabaseService.instance.currentUser?.id,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_profil.nama, style: T.m),
                      const SizedBox(height: 2),
                      Text(_profil.wa, style: T.s),
                      Text(_profil.email, style: T.s),
                    ],
                  ),
                ),
                RowAction(LucideIcons.pencil, onTap: _editProfil),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SectionHeader(
            'Alamat Penjemputan',
            action: '+ Tambah',
            onAction: _tambahAlamat,
          ),
          const SizedBox(height: 12),
          if (_alamat.isEmpty)
            const EmptyState(
              icon: LucideIcons.mapPin,
              title: 'Belum ada alamat',
              subtitle:
                  'Tambahkan alamat agar pengepul tahu\n'
                  'ke mana harus menjemput.',
            ),
          for (int i = 0; i < _alamat.length; i++) ...[
            _AlamatCard(
              data: _alamat[i],
              onEdit: () => _editAlamat(i),
              onHapus: () => _hapus(i),
              onUtama: () => _jadikanUtama(i),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 6),
          const SectionHeader('Lainnya'),
          const SizedBox(height: 12),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                MenuTile(
                  icon: LucideIcons.truck,
                  title: 'Permintaan Saya',
                  subtitle: 'Riwayat & status penjemputan',
                  onTap: () => goTab(context, R.wPermintaan, R.wDash),
                ),
                const Sep(),
                MenuTile(
                  icon: LucideIcons.leaf,
                  title: 'Dampak & Lencana',
                  subtitle: 'Kontribusimu untuk lingkungan',
                  onTap: () => Navigator.pushNamed(context, R.dampak),
                ),
                const Sep(),
                MenuTile(
                  icon: LucideIcons.chartLine,
                  title: 'Pusat Harga',
                  subtitle: 'Indeks harga rongsok terkini',
                  onTap: () => Navigator.pushNamed(context, R.harga),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                MenuTile(
                  icon: LucideIcons.logOut,
                  title: 'Keluar',
                  danger: true,
                  onTap: _keluar,
                ),
                const Sep(),
                MenuTile(
                  icon: LucideIcons.userX,
                  title: 'Nonaktifkan Akun',
                  subtitle: 'Hentikan sementara akun warga',
                  danger: true,
                  onTap: _nonaktifkan,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AlamatCard extends StatelessWidget {
  final AlamatData data;
  final VoidCallback onEdit;
  final VoidCallback onHapus;
  final VoidCallback onUtama;
  const _AlamatCard({
    required this.data,
    required this.onEdit,
    required this.onHapus,
    required this.onUtama,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onEdit,
      borderColor: data.utama ? AppColors.merk200 : AppColors.slate200,
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBox(
            data.label == 'Rumah'
                ? LucideIcons.house
                : data.label == 'Kantor'
                ? LucideIcons.building2
                : data.label == 'Warung'
                ? LucideIcons.store
                : LucideIcons.mapPin,
            size: 36,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(data.label, style: T.bodyBold),
                    if (data.utama) ...[
                      const SizedBox(width: 6),
                      const Pill(
                        'Utama',
                        bg: AppColors.merk50,
                        fg: AppColors.merk700,
                        fontSize: 10,
                        padding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${data.detail}, ${data.kelurahan}, ${data.kecamatan}',
                  style: T.s.copyWith(color: AppColors.slate600),
                ),
                if (data.patokan.isNotEmpty)
                  Text('Patokan: ${data.patokan}', style: T.s),
                if (!data.utama) ...[
                  const SizedBox(height: 6),
                  GestureDetector(
                    onTap: onUtama,
                    child: Text(
                      'Jadikan utama',
                      style: T.label.copyWith(color: AppColors.merk700),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            children: [
              RowAction(LucideIcons.pencil, onTap: onEdit),
              const SizedBox(height: 6),
              RowAction(LucideIcons.trash2, danger: true, onTap: onHapus),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProfilAvatar extends StatelessWidget {
  final String initials;
  final double size;
  final String image;
  final int? userId;
  final File? localImage;

  const _ProfilAvatar({
    required this.initials,
    required this.size,
    required this.image,
    required this.userId,
    this.localImage,
  });

  @override
  Widget build(BuildContext context) {
    final service = DatabaseService.instance;
    final fallback = InitialAvatar(
      initials,
      size: size,
      circle: true,
      bg: AppColors.nilai100,
      fg: AppColors.nilai700,
    );
    if (localImage != null) {
      return ClipOval(
        child: Image.file(
          localImage!,
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      );
    }
    if (image.isEmpty || userId == null) return fallback;
    return ClipOval(
      child: Image.network(
        service.privateMediaUri('user_avatar', userId!).toString(),
        headers: service.privateMediaHeaders,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}

class _DeactivateAccountDialog extends StatefulWidget {
  const _DeactivateAccountDialog();

  @override
  State<_DeactivateAccountDialog> createState() =>
      _DeactivateAccountDialogState();
}

class _DeactivateAccountDialogState extends State<_DeactivateAccountDialog> {
  final _controller = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Nonaktifkan Akun?'),
    content: Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Akun tidak dapat digunakan untuk masuk lagi. Riwayat transaksi tetap tersimpan.',
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _controller,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Kata sandi'),
            validator: (value) => (value ?? '').isEmpty
                ? 'Masukkan kata sandi untuk menonaktifkan akun.'
                : null,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: () {
          if (!_formKey.currentState!.validate()) return;
          Navigator.pop(context, _controller.text);
        },
        child: const Text('Nonaktifkan'),
      ),
    ],
  );
}

// ═══════════════════════════ UPDATE: Edit Profil ═══════════════════════════

class EditProfilScreen extends StatefulWidget {
  const EditProfilScreen({super.key});

  @override
  State<EditProfilScreen> createState() => _EditProfilScreenState();
}

class _EditProfilScreenState extends State<EditProfilScreen> {
  late final ProfilData _awal;
  late final _nama = TextEditingController(text: _awal.nama);
  late final _wa = TextEditingController(text: _awal.wa);
  late final _email = TextEditingController(text: _awal.email);
  final _oldPassword = TextEditingController();
  final _newPassword = TextEditingController();
  final _passwordConfirmation = TextEditingController();
  bool _init = false;
  File? _newAvatar;
  bool _pickingAvatar = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    final user = DatabaseService.instance.currentUser;
    _awal =
        (ModalRoute.of(context)?.settings.arguments as ProfilData?) ??
        ProfilData(user?.name ?? '', user?.phone ?? '', user?.email ?? '');
    _init = true;
  }

  @override
  void dispose() {
    _nama.dispose();
    _wa.dispose();
    _email.dispose();
    _oldPassword.dispose();
    _newPassword.dispose();
    _passwordConfirmation.dispose();
    super.dispose();
  }

  void _simpan() {
    if (_nama.text.trim().isEmpty || _wa.text.trim().isEmpty) {
      toast(context, 'Nama dan nomor WhatsApp wajib diisi');
      return;
    }
    final passwordError = profilePasswordValidationError(
      oldPassword: _oldPassword.text,
      newPassword: _newPassword.text,
      confirmation: _passwordConfirmation.text,
    );
    if (passwordError != null) {
      toast(context, passwordError);
      return;
    }
    Navigator.pop(
      context,
      ProfilData(
        _nama.text.trim(),
        _wa.text.trim(),
        _email.text.trim(),
        avatarImage: _awal.avatarImage,
        avatarFile: _newAvatar,
        oldPassword: _newPassword.text.isEmpty ? '' : _oldPassword.text,
        newPassword: _newPassword.text,
      ),
    );
  }

  Future<void> _pilihAvatar() async {
    if (_pickingAvatar) return;
    setState(() => _pickingAvatar = true);
    try {
      final selected = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 1200,
        maxHeight: 1200,
      );
      if (selected == null || !mounted) return;
      final file = File(selected.path);
      final fileSize = await file.length();
      if (!mounted) return;
      if (fileSize > 5 * 1024 * 1024) {
        toast(context, 'Ukuran foto maksimal 5 MB');
        return;
      }
      setState(() => _newAvatar = file);
    } on PlatformException catch (error) {
      if (mounted) toast(context, 'Gagal memilih foto: ${error.message}');
    } on FileSystemException catch (error) {
      if (mounted) toast(context, 'Gagal membaca foto: ${error.message}');
    } finally {
      if (mounted) setState(() => _pickingAvatar = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: subBar('Edit Profil', 'Perbarui data akunmu'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: GestureDetector(
              onTap: _pickingAvatar ? null : _pilihAvatar,
              child: Stack(
                children: [
                  _ProfilAvatar(
                    initials: _awal.nama
                        .trim()
                        .split(RegExp(r'\s+'))
                        .where((part) => part.isNotEmpty)
                        .take(2)
                        .map((part) => part[0].toUpperCase())
                        .join(),
                    size: 76,
                    image: _awal.avatarImage,
                    userId: DatabaseService.instance.currentUser?.id,
                    localImage: _newAvatar,
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: AppColors.merk600,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.putih, width: 2),
                      ),
                      child: const Icon(
                        LucideIcons.camera,
                        size: 14,
                        color: AppColors.putih,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(
              _pickingAvatar ? 'Memilih foto...' : 'Ketuk untuk mengubah foto',
              style: T.label.copyWith(color: AppColors.merk700),
            ),
          ),
          const SizedBox(height: 20),
          LabeledField(
            'Nama Lengkap',
            AppTextField(hint: 'Nama sesuai KTP', controller: _nama),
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
            'Alamat Email',
            AppTextField(
              hint: 'nama@email.com',
              controller: _email,
              keyboardType: TextInputType.emailAddress,
            ),
          ),
          const SizedBox(height: 20),
          Text('Ubah Kata Sandi', style: T.m),
          const SizedBox(height: 4),
          Text('Kosongkan jika tidak ingin mengganti.', style: T.s),
          const SizedBox(height: 12),
          LabeledField(
            'Kata sandi lama',
            AppTextField(
              hint: '••••••••',
              obscure: true,
              controller: _oldPassword,
            ),
          ),
          const SizedBox(height: 16),
          LabeledField(
            'Kata sandi baru',
            AppTextField(
              hint: 'Minimal 8 karakter',
              obscure: true,
              controller: _newPassword,
            ),
          ),
          const SizedBox(height: 16),
          LabeledField(
            'Konfirmasi kata sandi baru',
            AppTextField(
              hint: 'Ulangi kata sandi baru',
              obscure: true,
              controller: _passwordConfirmation,
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomActions(
        child: PrimaryButton(label: 'Simpan Perubahan', onTap: _simpan),
      ),
    );
  }
}

// ═══════════════════ CREATE / UPDATE / DELETE: Form Alamat ═══════════════════

class AlamatFormScreen extends StatefulWidget {
  const AlamatFormScreen({super.key});

  @override
  State<AlamatFormScreen> createState() => _AlamatFormScreenState();
}

class _AlamatFormScreenState extends State<AlamatFormScreen> {
  static const _labels = ['Rumah', 'Kantor', 'Warung', 'Lainnya'];

  AlamatData? _edit;
  int _label = 0;
  bool _utama = false;
  final _detail = TextEditingController();
  final _kel = TextEditingController();
  final _kec = TextEditingController();
  final _patokan = TextEditingController();
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    _edit = ModalRoute.of(context)?.settings.arguments as AlamatData?;
    final e = _edit;
    if (e != null) {
      _label = _labels.indexOf(e.label).clamp(0, _labels.length - 1);
      _utama = e.utama;
      _detail.text = e.detail;
      _kel.text = e.kelurahan;
      _kec.text = e.kecamatan;
      _patokan.text = e.patokan;
    } else {
      _kec.text = 'Karawang Barat';
    }
  }

  @override
  void dispose() {
    _detail.dispose();
    _kel.dispose();
    _kec.dispose();
    _patokan.dispose();
    super.dispose();
  }

  void _simpan() {
    if (_detail.text.trim().isEmpty ||
        _kel.text.trim().isEmpty ||
        _kec.text.trim().isEmpty) {
      toast(context, 'Lengkapi alamat, kelurahan, dan kecamatan');
      return;
    }
    Navigator.pop(
      context,
      AlamatData(
        id: _edit?.id,
        label: _labels[_label],
        detail: _detail.text.trim(),
        kelurahan: _kel.text.trim(),
        kecamatan: _kec.text.trim(),
        patokan: _patokan.text.trim(),
        utama: _utama,
      ),
    );
  }

  Future<void> _hapus() async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus alamat ini?',
      message: 'Alamat "${_labels[_label]}" akan dihapus dari akunmu.',
    );
    if (ok && mounted) Navigator.pop(context, hapusResult);
  }

  @override
  Widget build(BuildContext context) {
    final edit = _edit != null;
    return Scaffold(
      appBar: subBar(
        edit ? 'Edit Alamat' : 'Tambah Alamat',
        edit ? _edit!.label : 'Alamat penjemputan baru',
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Pratinjau peta
          Container(
            height: 120,
            decoration: BoxDecoration(
              color: const Color(0xFFE8F2EC),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.slate200),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Icon(
                  LucideIcons.mapPin,
                  size: 32,
                  color: AppColors.merk600,
                ),
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.putih,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.slate200),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.locateFixed,
                          size: 14,
                          color: AppColors.merk700,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Pakai lokasi saat ini',
                          style: T.xs.copyWith(color: AppColors.merk700),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const FieldLabel('Label alamat'),
          const SizedBox(height: 8),
          ChoicePills(
            items: _labels,
            selected: _label,
            onSelected: (i) => setState(() => _label = i),
          ),
          const SizedBox(height: 16),
          LabeledField(
            'Alamat lengkap',
            AppTextField(
              hint: 'Nama jalan, nomor rumah, RT/RW',
              controller: _detail,
              maxLines: 3,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: LabeledField(
                  'Kelurahan',
                  AppTextField(hint: 'Kelurahan', controller: _kel),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: LabeledField(
                  'Kecamatan',
                  AppTextField(hint: 'Kecamatan', controller: _kec),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          LabeledField(
            'Patokan (opsional)',
            AppTextField(
              hint: 'Contoh: pagar hijau, dekat masjid',
              controller: _patokan,
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: SwitchRow(
              title: 'Jadikan alamat utama',
              subtitle: 'Dipakai otomatis saat mengajukan penjemputan',
              value: _utama,
              onChanged: (v) => setState(() => _utama = v),
            ),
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
                label: edit ? 'Simpan Perubahan' : 'Simpan Alamat',
                onTap: _simpan,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
