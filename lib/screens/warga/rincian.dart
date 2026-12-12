import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/sengketa_model.dart';
import '../../models/transaksi_model.dart';
import '../../routes.dart';
import '../../services/database_service.dart';
import '../../theme.dart';
import '../../utils/pickup_ui_logic.dart';
import '../../widgets.dart';
import '../../widgets/private_photo_card.dart';
import '../../widgets/sengketa_status_info.dart';

class RincianScreen extends StatefulWidget {
  const RincianScreen({super.key});

  @override
  State<RincianScreen> createState() => _RincianScreenState();
}

class _RincianScreenState extends State<RincianScreen> {
  TransaksiModel? _request;
  SengketaModel? _sengketa;
  bool _loading = true;
  bool _saving = false;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _muat(ModalRoute.of(context)?.settings.arguments as TransaksiModel?);
  }

  Future<void> _muat(TransaksiModel? selected) async {
    try {
      if (selected == null) {
        final userId = DatabaseService.instance.currentUser?.id;
        if (userId == null) {
          throw const DatabaseException(
            'Silakan masuk untuk melihat transaksi.',
          );
        }
        final requests = await DatabaseService.instance.getTransaksi(
          filters: {'user_id': '$userId'},
        );
        selected = requests.cast<TransaksiModel?>().firstWhere(
          (item) => item?.status == 'ditimbang',
          orElse: () => null,
        );
      }
      final disputes = selected?.id == null
          ? <SengketaModel>[]
          : await DatabaseService.instance.getSengketaForRequest(selected!.id!);
      if (!mounted) return;
      setState(() {
        _request = selected;
        _sengketa = disputes.firstOrNull;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      toast(context, 'Gagal memuat rincian transaksi: $error');
    }
  }

  Future<void> _konfirmasi() async {
    final request = _request;
    final requestId = request?.id;
    if (requestId == null) return;
    setState(() => _saving = true);
    try {
      final saved = await DatabaseService.instance.pickupAction(
        requestId,
        'confirm',
      );
      if (!mounted) return;
      setState(() => _request = saved);
      toast(context, 'Transaksi berhasil dikonfirmasi');
      Navigator.pushNamed(context, R.dampak);
    } catch (error) {
      if (mounted) toast(context, 'Gagal mengonfirmasi transaksi: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _ajukanSengketa() async {
    final request = _request;
    final requestId = request?.id;
    if (requestId == null) return;
    final controller = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final complaint = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ajukan sengketa'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            minLines: 3,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: 'Jelaskan masalah',
              alignLabelWithHint: true,
            ),
            validator: (value) =>
                (value ?? '').trim().isEmpty ? 'Keterangan wajib diisi' : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              Navigator.pop(context, controller.text.trim());
            },
            child: const Text('Kirim'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (complaint == null || !mounted) return;
    setState(() => _saving = true);
    try {
      final created = await DatabaseService.instance.disputePickup(
        requestId,
        complaint,
      );
      if (!mounted) return;
      setState(() => _sengketa = created);
      toast(context, 'Sengketa berhasil diajukan');
    } catch (error) {
      if (mounted) toast(context, 'Gagal mengajukan sengketa: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _statusLabel(String status) => switch (status) {
    'menunggu' => 'Menunggu Respons',
    'dijadwalkan' => 'Dijadwalkan',
    'dijemput' => 'Sedang Dijemput',
    'ditimbang' => 'Menunggu Konfirmasi',
    'selesai' => 'Selesai',
    'dibatalkan' => 'Dibatalkan',
    _ => status,
  };

  Widget _weightWarning(Map<String, dynamic> item) {
    final estimatedKg = double.tryParse(item['weight_kg']?.toString() ?? '');
    final actualKg = double.tryParse(item['actual_kg']?.toString() ?? '');
    if (estimatedKg == null || actualKg == null) {
      return const SizedBox.shrink();
    }
    final difference = pickupWeightDifference(
      estimatedKg: estimatedKg,
      actualKg: actualKg,
    );
    if (difference == null) return const SizedBox.shrink();
    final name = item['name']?.toString() ?? 'Barang';
    final direction = difference.aboveEstimate ? 'di atas' : 'di bawah';
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.nilai50,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            LucideIcons.triangleAlert,
            size: 16,
            color: AppColors.nilai700,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Berat $name ${difference.percentage.toStringAsFixed(0)}% '
              '$direction estimasi. Ini hanya peringatan. Cek kembali '
              'timbangan bersama pengepul sebelum konfirmasi.',
              style: T.s.copyWith(color: AppColors.nilai700),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final request = _request;
    final total = request?.finalTotal ?? request?.estimatedTotal ?? 0;
    final trackerStep = request == null
        ? null
        : pickupTrackerStep(request.status);
    return Scaffold(
      appBar: subBar(
        request?.code ?? 'Rincian Transaksi',
        request?.collectorName ?? 'Data transaksi',
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : request == null
          ? const EmptyState(
              icon: LucideIcons.inbox,
              title: 'Transaksi tidak tersedia',
              subtitle: 'Belum ada hasil timbang untuk ditampilkan.',
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Status permintaan', style: T.bodyBold),
                      const SizedBox(height: 8),
                      StatusPill(
                        _statusLabel(request.status),
                        tone: request.status == 'selesai'
                            ? Tone.merk
                            : request.status == 'dibatalkan'
                            ? Tone.rose
                            : Tone.violet,
                      ),
                      const SizedBox(height: 12),
                      if (request.status == 'dibatalkan')
                        InfoBox(
                          icon: LucideIcons.circleX,
                          title: 'Permintaan dibatalkan',
                          text:
                              'Dibatalkan oleh ${request.cancelledBy ?? 'pihak yang tidak diketahui'}. '
                              'Alasan: ${request.cancelReason.isEmpty ? '-' : request.cancelReason}',
                          bg: AppColors.rose50,
                          fg: AppColors.rose600,
                          textColor: AppColors.slate600,
                        )
                      else if (trackerStep != null)
                        StatusTracker(
                          current: trackerStep,
                          activeColor: AppColors.merk600,
                        ),
                      const SizedBox(height: 14),
                      Text(
                        'Jadwal · ${request.pickupDate} · ${request.timeSlot}',
                        style: T.s,
                      ),
                      Text(
                        request.address['detail']?.toString() ?? '',
                        style: T.s,
                      ),
                    ],
                  ),
                ),
                if (request.photoImage.isNotEmpty && request.id != null) ...[
                  const SizedBox(height: 12),
                  PrivatePhotoCard(
                    kind: 'pickup_photo',
                    id: request.id!,
                    title: 'Foto barang dari permintaan',
                  ),
                ],
                if (_sengketa != null) ...[
                  const SizedBox(height: 12),
                  SengketaStatusInfo(
                    sengketa: _sengketa!,
                    includeComplaint: true,
                  ),
                ],
                const SizedBox(height: 12),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const IconBox(
                            LucideIcons.scale,
                            bg: AppColors.violet50,
                            fg: AppColors.violet600,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Hasil timbang di tempat',
                              style: T.bodyBold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      for (int i = 0; i < request.items.length; i++) ...[
                        if (i > 0) const Sep(),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      request.items[i]['name']?.toString() ??
                                          'Barang',
                                      style: T.bodyBold,
                                    ),
                                    Text(
                                      '${request.items[i]['actual_kg'] ?? request.items[i]['weight_kg'] ?? 0} kg · ${rupiah(int.tryParse(request.items[i]['price']?.toString() ?? '') ?? 0)}/kg',
                                      style: T.s,
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                rupiah(
                                  ((double.tryParse(
                                                (request.items[i]['actual_kg'] ??
                                                            request
                                                                .items[i]['weight_kg'])
                                                        ?.toString() ??
                                                    '',
                                              ) ??
                                              0) *
                                          (int.tryParse(
                                                request.items[i]['price']
                                                        ?.toString() ??
                                                    '',
                                              ) ??
                                              0))
                                      .round(),
                                ),
                                style: T.bodyBold,
                              ),
                            ],
                          ),
                        ),
                        _weightWarning(request.items[i]),
                      ],
                      const Sep(),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Total dibayar tunai', style: T.body),
                          Text(
                            rupiah(total),
                            style: T.l.copyWith(color: AppColors.nilai700),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
      bottomNavigationBar: request?.status == 'ditimbang'
          ? BottomActions(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PrimaryButton(
                    label: _saving
                        ? 'Menyimpan...'
                        : 'Konfirmasi & Terima Tunai',
                    onTap: _saving ? () {} : _konfirmasi,
                  ),
                  const SizedBox(height: 10),
                  OutlineButton(
                    label: 'Ajukan Sengketa',
                    color: AppColors.rose600,
                    onTap: _saving ? () {} : _ajukanSengketa,
                  ),
                ],
              ),
            )
          : null,
    );
  }
}
