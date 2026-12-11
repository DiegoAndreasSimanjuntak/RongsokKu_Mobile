import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:image_picker/image_picker.dart';
import '../../models/topup_model.dart';
import '../../theme.dart';
import '../../widgets.dart';
import '../../services/database_service.dart';
import 'shell.dart';

class DompetScreen extends StatefulWidget {
  const DompetScreen({super.key});

  @override
  State<DompetScreen> createState() => _DompetScreenState();
}

class _DompetScreenState extends State<DompetScreen> {
  final _mutasi = <_Mutasi>[];
  final _pendingTopups = <TopupModel>[];
  final _rejectedTopups = <TopupModel>[];
  int _saldo = 0;
  int _collectorId = 0;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    try {
      final userId = DatabaseService.instance.currentUser?.id;
      if (userId == null) {
        throw const DatabaseException('Silakan masuk untuk melihat dompet.');
      }
      final collectors = await DatabaseService.instance.getPengepul(
        filters: {'user_id': '$userId'},
      );
      if (collectors.isEmpty || collectors.first.id == null) {
        throw const DatabaseException('Profil pengepul tidak ditemukan.');
      }
      final collector = collectors.first;
      final topups = await DatabaseService.instance.getTopups(
        filters: {'collector_id': '${collector.id}'},
      );
      final requests = await DatabaseService.instance.getTransaksi(
        filters: {'collector_id': '${collector.id}'},
      );
      final mutations = <_Mutasi>[];
      final pendingTopups = topups
          .where((topup) => topup.status == 'menunggu')
          .toList();
      final rejectedTopups = topups
          .where((topup) => topup.status == 'ditolak')
          .toList();
      for (final topup in topups) {
        if (topup.status == 'disetujui') {
          mutations.add(
            _Mutasi(
              LucideIcons.wallet,
              'Top-up disetujui',
              '${topup.createdAt} · ${topup.code}',
              '+ ${rupiah(topup.amount)}',
              true,
            ),
          );
        }
      }
      for (final request in requests.where(
        (item) => item.status == 'selesai',
      )) {
        final commission =
            (((request.finalTotal ?? request.estimatedTotal) * 0.05).round());
        mutations.add(
          _Mutasi(
            LucideIcons.recycle,
            'Komisi ${request.code}',
            'Selesai · 5% × ${rupiah(request.finalTotal ?? request.estimatedTotal)}',
            '− ${rupiah(commission)}',
            false,
          ),
        );
      }
      if (!mounted) return;
      setState(() {
        _collectorId = collector.id!;
        _saldo = calculateCollectorBalance(topups, requests);
        _mutasi
          ..clear()
          ..addAll(mutations);
        _pendingTopups
          ..clear()
          ..addAll(pendingTopups);
        _rejectedTopups
          ..clear()
          ..addAll(rejectedTopups);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      toast(context, 'Gagal memuat dompet: $error');
    }
  }

  Future<void> _ajukanTopup() async {
    final result = await showDialog<_TopupRequest>(
      context: context,
      builder: (_) => const _TopupRequestDialog(),
    );
    if (result == null || !mounted) return;
    setState(() => _saving = true);
    try {
      await DatabaseService.instance.createTopup(
        TopupModel(
          code: 'TOP-${DateTime.now().millisecondsSinceEpoch}',
          collectorId: _collectorId,
          amount: result.amount,
          sender: result.sender,
        ),
        proofImage: result.proof,
      );
      if (!mounted) return;
      toast(context, 'Permintaan top-up berhasil dikirim');
      await _muat();
    } catch (error) {
      if (mounted) toast(context, 'Gagal mengajukan top-up: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: subBar('Dompet & Saldo', 'Deposit untuk komisi platform'),
      bottomNavigationBar: pengepulNav(context, 4),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _muat,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Kartu saldo
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [AppColors.merk700, Color(0xFF069669)],
                        stops: [0, 0.625],
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Saldo tersedia',
                          style: T.s.copyWith(color: AppColors.merk100),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          rupiah(_saldo),
                          style: T.xl.copyWith(color: AppColors.putih),
                        ),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: (_saldo / 200000).clamp(0.0, 1.0),
                            minHeight: 6,
                            backgroundColor: AppColors.putih.withValues(
                              alpha: 0.2,
                            ),
                            valueColor: const AlwaysStoppedAnimation(
                              AppColors.nilai500,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Batas minimum Rp 50.000',
                              style: T.xs.copyWith(
                                color: AppColors.merk100,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                            Text(
                              collectorCanAcceptRequests(_saldo)
                                  ? 'Saldo memenuhi batas minimum'
                                  : 'Kurang ${rupiah(minimumCollectorDeposit - _saldo)}',
                              style: T.xs.copyWith(
                                color: AppColors.merk100,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        PrimaryButton.amber(
                          label: _saving
                              ? 'Mengirim...'
                              : 'Isi Saldo via Transfer',
                          onTap: _saving ? () {} : _ajukanTopup,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  const InfoBox(
                    icon: LucideIcons.info,
                    title: 'Rekening tujuan belum dikonfigurasi',
                    text:
                        'Hubungi admin untuk memastikan nomor rekening resmi sebelum transfer.',
                    bg: AppColors.sky50,
                    fg: AppColors.sky700,
                  ),
                  const SizedBox(height: 12),
                  for (final topup in _pendingTopups) ...[
                    AppCard(
                      color: AppColors.sky50,
                      borderColor: const Color(0xFFBAE6FD),
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          const IconBox(
                            LucideIcons.clock,
                            bg: AppColors.putih,
                            fg: AppColors.sky700,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Top-up ${rupiah(topup.amount)} menunggu verifikasi',
                                  style: T.bodyBold.copyWith(
                                    color: AppColors.sky700,
                                  ),
                                ),
                                Text(
                                  topup.code,
                                  style: T.s.copyWith(color: AppColors.sky700),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  for (final topup in _rejectedTopups) ...[
                    AppCard(
                      color: AppColors.rose50,
                      borderColor: AppColors.rose100,
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const IconBox(
                            LucideIcons.circleAlert,
                            bg: AppColors.putih,
                            fg: AppColors.rose600,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Top-up ${rupiah(topup.amount)} ditolak',
                                  style: T.bodyBold.copyWith(
                                    color: AppColors.rose700,
                                  ),
                                ),
                                Text(
                                  '${topup.code} · ${topup.createdAt}',
                                  style: T.s.copyWith(color: AppColors.rose700),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  topup.note.isNotEmpty
                                      ? topup.note
                                      : 'Silakan hubungi admin untuk mengetahui alasan penolakan.',
                                  style: T.s.copyWith(
                                    color: AppColors.slate700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  const SizedBox(height: 16),
                  const SectionHeader('Mutasi Saldo'),
                  const SizedBox(height: 12),
                  if (_mutasi.isEmpty)
                    const EmptyState(
                      icon: LucideIcons.wallet,
                      title: 'Belum ada mutasi saldo',
                      subtitle:
                          'Top-up yang disetujui dan komisi akan muncul di sini.',
                    )
                  else
                    AppCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 4,
                      ),
                      child: Column(
                        children: [
                          for (int i = 0; i < _mutasi.length; i++) ...[
                            if (i > 0) const Sep(),
                            _MutasiRow(_mutasi[i]),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class _TopupRequestDialog extends StatefulWidget {
  const _TopupRequestDialog();

  @override
  State<_TopupRequestDialog> createState() => _TopupRequestDialogState();
}

class _TopupRequestDialogState extends State<_TopupRequestDialog> {
  final _amountController = TextEditingController();
  final _senderController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  File? _proofImage;
  String? _proofError;
  bool _pickingProof = false;

  @override
  void dispose() {
    _amountController.dispose();
    _senderController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    if (_proofImage == null) {
      setState(() => _proofError = 'Pilih bukti transfer sebelum mengirim.');
      return;
    }
    final amount = int.parse(_amountController.text.replaceAll('.', ''));
    final sender = _senderController.text.trim();
    Navigator.pop(context, (
      amount: amount,
      sender: sender,
      proof: _proofImage!,
    ));
  }

  Future<void> _pilihBukti() async {
    if (_pickingProof) return;
    setState(() => _pickingProof = true);
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (picked == null || !mounted) return;
      final file = File(picked.path);
      if (await file.length() > 5 * 1024 * 1024) {
        setState(() {
          _proofError = 'Ukuran foto maksimal 5 MB.';
          _pickingProof = false;
        });
        return;
      }
      setState(() {
        _proofImage = file;
        _proofError = null;
      });
    } on PlatformException catch (error) {
      if (mounted) toast(context, 'Gagal memilih foto: ${error.message}');
    } on FileSystemException catch (error) {
      if (mounted) toast(context, 'Gagal membaca foto: ${error.message}');
    } finally {
      if (mounted) setState(() => _pickingProof = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Ajukan top-up'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _amountController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Nominal (Rp)'),
                validator: (value) {
                  final amount = int.tryParse(
                    (value ?? '').replaceAll('.', ''),
                  );
                  return amount == null || amount <= 0
                      ? 'Masukkan nominal lebih dari 0'
                      : null;
                },
              ),
              TextFormField(
                controller: _senderController,
                decoration: const InputDecoration(
                  labelText: 'Nama pengirim transfer',
                ),
                validator: (value) => (value ?? '').trim().isEmpty
                    ? 'Nama pengirim wajib diisi'
                    : null,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _pickingProof ? null : _pilihBukti,
                icon: const Icon(LucideIcons.image),
                label: Text(
                  _pickingProof
                      ? 'Memilih foto...'
                      : _proofImage == null
                      ? 'Pilih bukti transfer'
                      : 'Ganti bukti transfer',
                ),
              ),
              if (_proofImage != null) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 240,
                    height: 110,
                    child: Image.file(
                      _proofImage!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          const Text('Pratinjau foto tidak tersedia.'),
                    ),
                  ),
                ),
              ],
              if (_proofError != null) ...[
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _proofError!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              ],
              const SizedBox(height: 4),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('Format gambar · Maksimal 5 MB'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Kirim')),
      ],
    );
  }
}

typedef _TopupRequest = ({int amount, String sender, File proof});

class _Mutasi {
  final IconData icon;
  final String title;
  final String detail;
  final String amount;
  final bool credit;

  const _Mutasi(this.icon, this.title, this.detail, this.amount, this.credit);
}

class _MutasiRow extends StatelessWidget {
  final _Mutasi m;
  const _MutasiRow(this.m);

  @override
  Widget build(BuildContext context) {
    final masuk = m.credit;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          IconBox(
            m.icon,
            size: 36,
            bg: masuk ? AppColors.merk50 : AppColors.slate100,
            fg: masuk ? AppColors.merk700 : AppColors.slate600,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(m.title, style: T.bodyBold),
                Text(m.detail, style: T.s),
              ],
            ),
          ),
          Text(
            m.amount,
            style: T.bodyBold.copyWith(
              color: masuk ? AppColors.merk600 : AppColors.slate900,
            ),
          ),
        ],
      ),
    );
  }
}
