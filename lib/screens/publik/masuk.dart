import 'package:flutter/material.dart';
import '../../routes.dart';
import '../../theme.dart';
import '../../widgets.dart';
import '../../services/database_service.dart';

class MasukScreen extends StatefulWidget {
  const MasukScreen({super.key});

  @override
  State<MasukScreen> createState() => _MasukScreenState();
}

class _MasukScreenState extends State<MasukScreen> {
  static const _demoPassword = 'Demo12345!';
  bool _ingat = true;
  bool _loading = false;
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _masuk() async {
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      toast(context, 'Masukkan email dan kata sandi');
      return;
    }
    setState(() => _loading = true);
    try {
      final user = await DatabaseService.instance.login(
        _email.text.trim(),
        _password.text,
      );
      DatabaseService.instance.currentUser = user;
      if (!mounted) return;
      final route = switch (user.role) {
        'admin' => R.adDash,
        'pengepul' => R.pDash,
        _ => R.wDash,
      };
      Navigator.pushNamedAndRemoveUntil(context, route, (route) => false);
    } catch (error) {
      if (mounted) toast(context, 'Gagal masuk: $error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _masukDemo(String email) async {
    _email.text = email;
    _password.text = _demoPassword;
    await _masuk();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          children: [
            const Align(alignment: Alignment.centerLeft, child: BrandLogo()),
            const SizedBox(height: 24),
            const Text('Selamat datang kembali', style: T.xl),
            const SizedBox(height: 6),
            Text(
              'Masuk untuk melanjutkan penjualan atau penjemputan rongsok.',
              style: T.body.copyWith(color: AppColors.slate500),
            ),
            const SizedBox(height: 28),
            const FieldLabel('Email'),
            const SizedBox(height: 8),
            AppTextField(
              hint: 'demo.warga@rongsokku.test',
              controller: _email,
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 18),
            const FieldLabel('Kata sandi'),
            const SizedBox(height: 8),
            AppTextField(
              hint: '••••••••',
              obscure: true,
              controller: _password,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                GestureDetector(
                  onTap: () => setState(() => _ingat = !_ingat),
                  child: Row(
                    children: [
                      Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: _ingat
                              ? AppColors.emerald
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: _ingat ? AppColors.emerald : AppColors.line,
                            width: 1.6,
                          ),
                        ),
                        child: _ingat
                            ? const Icon(
                                Icons.check,
                                size: 14,
                                color: Colors.white,
                              )
                            : null,
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Ingat saya',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () {},
                  child: const Text(
                    'Lupa sandi?',
                    style: TextStyle(
                      color: AppColors.emerald,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            PrimaryButton(label: 'Masuk', onTap: _loading ? () {} : _masuk),
            const SizedBox(height: 24),
            Row(
              children: const [
                Expanded(child: Divider(color: AppColors.line)),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'Akun demo',
                    style: TextStyle(color: AppColors.inkMuted, fontSize: 13),
                  ),
                ),
                Expanded(child: Divider(color: AppColors.line)),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Ketuk akun demo untuk mengisi dan masuk',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.inkMuted, fontSize: 13),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                children: [
                  _DemoRow(
                    'Warga',
                    'demo.warga@rongsokku.test',
                    _demoPassword,
                    onTap: _loading
                        ? () {}
                        : () => _masukDemo('demo.warga@rongsokku.test'),
                  ),
                  const Divider(height: 1, color: AppColors.line),
                  _DemoRow(
                    'Pengepul',
                    'demo.pengepul@rongsokku.test',
                    _demoPassword,
                    onTap: _loading
                        ? () {}
                        : () => _masukDemo('demo.pengepul@rongsokku.test'),
                  ),
                  const Divider(height: 1, color: AppColors.line),
                  _DemoRow(
                    'Lapak Berkah',
                    'demo.pengepul2@rongsokku.test',
                    _demoPassword,
                    onTap: _loading
                        ? () {}
                        : () => _masukDemo('demo.pengepul2@rongsokku.test'),
                  ),
                  const Divider(height: 1, color: AppColors.line),
                  _DemoRow(
                    'Mandiri Adiarsa',
                    'demo.pengepul3@rongsokku.test',
                    _demoPassword,
                    onTap: _loading
                        ? () {}
                        : () => _masukDemo('demo.pengepul3@rongsokku.test'),
                  ),
                  const Divider(height: 1, color: AppColors.line),
                  _DemoRow(
                    'Admin',
                    'demo.admin@rongsokku.test',
                    _demoPassword,
                    onTap: _loading
                        ? () {}
                        : () => _masukDemo('demo.admin@rongsokku.test'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Center(
              child: GestureDetector(
                onTap: () => Navigator.pushNamed(context, R.daftar),
                child: Text.rich(
                  TextSpan(
                    style: const TextStyle(
                      color: AppColors.inkMuted,
                      fontSize: 14,
                    ),
                    children: const [
                      TextSpan(text: 'Belum punya akun? '),
                      TextSpan(
                        text: 'Daftar sekarang',
                        style: TextStyle(
                          color: AppColors.emerald,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DemoRow extends StatelessWidget {
  final String role;
  final String email;
  final String password;
  final VoidCallback onTap;
  const _DemoRow(this.role, this.email, this.password, {required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          children: [
            Text(
              role,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    email,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      color: AppColors.inkMuted,
                      fontSize: 12.5,
                    ),
                  ),
                  Text(
                    'Sandi: $password',
                    style: const TextStyle(
                      color: AppColors.inkMuted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
