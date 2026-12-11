import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../routes.dart';
import '../../theme.dart';
import '../../widgets.dart';
import '../../models/user_model.dart';
import '../../services/database_service.dart';

class DaftarScreen extends StatefulWidget {
  const DaftarScreen({super.key});

  @override
  State<DaftarScreen> createState() => _DaftarScreenState();
}

class _DaftarScreenState extends State<DaftarScreen> {
  int _peran = 0; // 0 warga, 1 pengepul
  final _nama = TextEditingController();
  final _namaLapak = TextEditingController();
  final _alamatLapak = TextEditingController();
  final _wa = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  File? _ktpImage;
  File? _shopImage;
  bool _saving = false;

  @override
  void dispose() {
    _nama.dispose();
    _namaLapak.dispose();
    _alamatLapak.dispose();
    _wa.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _pilihFoto({required bool ktp}) async {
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
      setState(() {
        if (ktp) {
          _ktpImage = file;
        } else {
          _shopImage = file;
        }
      });
    } on PlatformException catch (error) {
      if (mounted) toast(context, 'Gagal memilih foto: ${error.message}');
    } on FileSystemException catch (error) {
      if (mounted) toast(context, 'Gagal membaca foto: ${error.message}');
    }
  }

  Future<void> _daftar() async {
    if (_nama.text.trim().isEmpty ||
        _wa.text.trim().isEmpty ||
        _email.text.trim().isEmpty ||
        _password.text.length < 8 ||
        (_peran == 1 &&
            (_namaLapak.text.trim().isEmpty ||
                _alamatLapak.text.trim().isEmpty))) {
      toast(
        context,
        'Lengkapi semua data wajib; kata sandi minimal 8 karakter',
      );
      return;
    }
    if (_peran == 1 && (_ktpImage == null || _shopImage == null)) {
      toast(context, 'Unggah foto KTP dan foto lapak untuk verifikasi');
      return;
    }

    setState(() => _saving = true);
    try {
      final service = DatabaseService.instance;
      final user = _peran == 1
          ? await service.registerCollector(
              name: _nama.text.trim(),
              email: _email.text.trim(),
              phone: _wa.text.trim(),
              password: _password.text,
              shopName: _namaLapak.text.trim(),
              shopAddress: _alamatLapak.text.trim(),
              district: 'Karawang Barat',
              ktpImage: _ktpImage!,
              shopImage: _shopImage!,
            )
          : await service.createUser(
              UserModel(
                name: _nama.text.trim(),
                email: _email.text.trim(),
                phone: _wa.text.trim(),
                role: 'warga',
                status: 'active',
              ),
              password: _password.text,
            );
      service.currentUser = user;
      if (!mounted) return;
      toast(
        context,
        _peran == 0
            ? 'Akun warga berhasil dibuat'
            : 'Lapak terdaftar · menunggu verifikasi admin',
      );
      Navigator.pushNamed(context, _peran == 0 ? R.wDash : R.pDash);
    } catch (error) {
      if (mounted) toast(context, 'Gagal membuat akun: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: subBar('Buat Akun RongsokKu', 'Gratis, kurang dari 2 menit'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          const FieldLabel('Daftar sebagai'),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _RoleCard(
                  icon: LucideIcons.house,
                  title: 'Warga',
                  subtitle: 'Saya ingin menjual rongsok',
                  selected: _peran == 0,
                  onTap: () => setState(() => _peran = 0),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _RoleCard(
                  icon: LucideIcons.truck,
                  title: 'Pengepul',
                  subtitle: 'Saya membeli & menjemput',
                  selected: _peran == 1,
                  onTap: () => setState(() => _peran = 1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          const FieldLabel('Nama Lengkap'),
          const SizedBox(height: 8),
          AppTextField(hint: 'Nama sesuai KTP', controller: _nama),
          if (_peran == 1) ...[
            const SizedBox(height: 18),
            const FieldLabel('Nama Lapak'),
            const SizedBox(height: 8),
            AppTextField(
              hint: 'Contoh: Lapak Hijau Karawang',
              controller: _namaLapak,
            ),
            const SizedBox(height: 18),
            const FieldLabel('Alamat Lapak'),
            const SizedBox(height: 8),
            AppTextField(
              hint: 'Nama jalan & nomor',
              maxLines: 2,
              controller: _alamatLapak,
            ),
            const SizedBox(height: 18),
            _RegistrationImageField(
              title: 'Foto KTP pemilik',
              subtitle: 'Wajib untuk verifikasi · maks. 5 MB',
              image: _ktpImage,
              onTap: () => _pilihFoto(ktp: true),
            ),
            const SizedBox(height: 12),
            _RegistrationImageField(
              title: 'Foto lapak',
              subtitle: 'Tampilkan kondisi lapak · maks. 5 MB',
              image: _shopImage,
              onTap: () => _pilihFoto(ktp: false),
            ),
          ],
          const SizedBox(height: 18),
          const FieldLabel('Nomor WhatsApp'),
          const SizedBox(height: 8),
          AppTextField(hint: '08xxxxxxxxxx', controller: _wa),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Expanded(child: _LabeledField('Kecamatan', 'Karawang Barat')),
              SizedBox(width: 12),
              Expanded(child: _LabeledField('Kelurahan', 'Adiarsa Timur')),
            ],
          ),
          const SizedBox(height: 18),
          const FieldLabel('Alamat Email'),
          const SizedBox(height: 8),
          AppTextField(
            hint: 'nama@email.com',
            controller: _email,
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 18),
          const FieldLabel('Kata Sandi'),
          const SizedBox(height: 8),
          AppTextField(
            hint: 'Minimal 8 karakter',
            obscure: true,
            controller: _password,
          ),
          if (_peran == 1) ...[
            const SizedBox(height: 16),
            const InfoBox(
              icon: LucideIcons.shieldCheck,
              text:
                  'Lapak baru akan diverifikasi admin (KTP & foto lapak) '
                  'sebelum tampil di pencarian warga.',
              bg: AppColors.sky50,
              fg: AppColors.sky700,
            ),
          ],
        ],
      ),
      bottomNavigationBar: BottomActions(
        child: Padding(
          padding: EdgeInsets.zero,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PrimaryButton(
                label: 'Buat Akun',
                onTap: _saving ? () {} : _daftar,
              ),
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Text.rich(
                  TextSpan(
                    style: const TextStyle(
                      color: AppColors.inkMuted,
                      fontSize: 14,
                    ),
                    children: const [
                      TextSpan(text: 'Sudah punya akun? '),
                      TextSpan(
                        text: 'Masuk',
                        style: TextStyle(
                          color: AppColors.emerald,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RegistrationImageField extends StatelessWidget {
  final String title;
  final String subtitle;
  final File? image;
  final VoidCallback onTap;

  const _RegistrationImageField({
    required this.title,
    required this.subtitle,
    required this.image,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(14),
    child: Container(
      height: 110,
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.slate50,
        border: Border.all(color: AppColors.slate200),
        borderRadius: BorderRadius.circular(14),
      ),
      child: image == null
          ? Row(
              children: [
                const SizedBox(width: 14),
                const Icon(
                  LucideIcons.imagePlus,
                  size: 25,
                  color: AppColors.slate500,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: T.bodyBold),
                      Text(subtitle, style: T.xs),
                      const Text('Ketuk untuk memilih foto'),
                    ],
                  ),
                ),
                const Icon(LucideIcons.chevronRight),
                const SizedBox(width: 10),
              ],
            )
          : Row(
              children: [
                const SizedBox(width: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: Image.file(
                    image!,
                    width: 90,
                    height: 90,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: T.bodyBold),
                      const Text('Foto siap diunggah'),
                      Text(
                        'Ketuk untuk mengganti',
                        style: T.xs.copyWith(color: AppColors.merk700),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
              ],
            ),
    ),
  );
}

class _RoleCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;
  const _RoleCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? AppColors.merk50 : AppColors.putih,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? AppColors.merk500 : AppColors.slate200,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected ? AppColors.emerald : AppColors.bg,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    icon,
                    size: 20,
                    color: selected ? Colors.white : AppColors.inkMuted,
                  ),
                ),
                const Spacer(),
                if (selected)
                  const Icon(
                    LucideIcons.circleCheck,
                    color: AppColors.emerald,
                    size: 20,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: const TextStyle(
                color: AppColors.inkMuted,
                fontSize: 12,
                height: 1.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LabeledField extends StatelessWidget {
  final String label;
  final String value;
  const _LabeledField(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(label),
        const SizedBox(height: 8),
        AppTextField(hint: label, value: value),
      ],
    );
  }
}
