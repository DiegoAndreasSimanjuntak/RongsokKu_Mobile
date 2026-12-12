import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/transaksi_model.dart';
import '../../services/database_service.dart';
import '../../theme.dart';
import '../../widgets.dart';
import '../../widgets/private_photo_card.dart';

class TimbangScreen extends StatefulWidget {
  const TimbangScreen({super.key});

  @override
  State<TimbangScreen> createState() => _TimbangScreenState();
}

class _TimbangScreenState extends State<TimbangScreen> {
  TransaksiModel? _request;
  final List<Map<String, dynamic>> _items = [];
  final List<TextEditingController> _ctrl = [];
  int _saldo = 0;
  bool _initialized = false;
  bool _saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _request = ModalRoute.of(context)?.settings.arguments as TransaksiModel?;
    final request = _request;
    if (request != null) {
      _items.addAll(request.items.map(Map<String, dynamic>.from));
      for (final item in _items) {
        _ctrl.add(
          TextEditingController(
            text:
                item['actual_kg']?.toString() ??
                item['weight_kg']?.toString() ??
                '0',
          ),
        );
      }
      final collectorId = request.collectorId;
      if (collectorId != null) _muatSaldo(collectorId);
    }
  }

  Future<void> _muatSaldo(int collectorId) async {
    try {
      final topups = await DatabaseService.instance.getTopups(
        filters: {'collector_id': '$collectorId'},
      );
      final requests = await DatabaseService.instance.getTransaksi(
        filters: {'collector_id': '$collectorId'},
      );
      if (mounted) {
        setState(() => _saldo = calculateCollectorBalance(topups, requests));
      }
    } catch (error) {
      if (mounted) toast(context, 'Gagal memuat saldo: $error');
    }
  }

  @override
  void dispose() {
    for (final c in _ctrl) {
      c.dispose();
    }
    super.dispose();
  }

  double _kg(int i) => double.tryParse(_ctrl[i].text.replaceAll(',', '.')) ?? 0;

  int get _total => [
    for (int i = 0; i < _items.length; i++) (_kg(i) * _price(i)).round(),
  ].fold(0, (a, b) => a + b);

  int _price(int index) =>
      int.tryParse(_items[index]['price']?.toString() ?? '') ?? 0;

  double _estimatedKg(int index) =>
      double.tryParse(_items[index]['weight_kg']?.toString() ?? '') ?? 0;

  String _name(int index) => _items[index]['name']?.toString() ?? '';

  String _initials(String value) => value
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .take(2)
      .map((part) => part[0].toUpperCase())
      .join();

  Future<void> _simpanHasil() async {
    final request = _request;
    if (request?.id == null) {
      toast(context, 'Permintaan tidak ditemukan');
      return;
    }
    if (_items.isEmpty) {
      toast(
        context,
        'Isi hasil timbang setiap barang dengan angka lebih dari 0',
      );
      return;
    }
    for (var index = 0; index < _ctrl.length; index++) {
      if (_kg(index) <= 0) {
        toast(
          context,
          'Isi hasil timbang setiap barang dengan angka lebih dari 0',
        );
        return;
      }
    }
    final updatedItems = [
      for (int index = 0; index < _items.length; index++)
        {..._items[index], 'actual_kg': _kg(index)},
    ];
    final totalWeight = [
      for (int index = 0; index < _items.length; index++) _kg(index),
    ].fold<double>(0, (sum, value) => sum + value);
    final updated = TransaksiModel(
      id: request!.id,
      code: request.code,
      userId: request.userId,
      collectorId: request.collectorId,
      collectorName: request.collectorName,
      userName: request.userName,
      status: 'ditimbang',
      pickupDate: request.pickupDate,
      timeSlot: request.timeSlot,
      address: request.address,
      notes: request.notes,
      cancelReason: request.cancelReason,
      items: updatedItems,
      scheduledAt: request.scheduledAt,
      pickedAt: request.pickedAt,
      weighedAt: request.weighedAt,
      completedAt: request.completedAt,
      cancelledBy: request.cancelledBy,
      estimatedWeight: request.estimatedWeight,
      estimatedTotal: request.estimatedTotal,
      finalWeight: totalWeight,
      finalTotal: _total,
      photoImage: request.photoImage,
    );
    setState(() => _saving = true);
    try {
      await DatabaseService.instance.updateTransaksi(request.id!, updated);
      if (!mounted) return;
      toast(context, 'Hasil timbang berhasil dikirim ke warga');
      Navigator.pop(context);
    } catch (error) {
      if (mounted) toast(context, 'Gagal menyimpan hasil timbang: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _total;
    final komisi = (total * 0.05).round();
    final request = _request;
    return Scaffold(
      appBar: subBar(
        request?.code ?? 'Permintaan',
        request?.userName ?? 'Data tidak tersedia',
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (request == null)
            const EmptyState(
              icon: LucideIcons.inbox,
              title: 'Permintaan tidak tersedia',
              subtitle: 'Buka permintaan dari daftar pengepul.',
            )
          else ...[
            // Kartu warga
            AppCard(
              child: Column(
                children: [
                  Row(
                    children: [
                      InitialAvatar(
                        _initials(request.userName),
                        size: 40,
                        circle: true,
                        bg: AppColors.nilai100,
                        fg: AppColors.nilai700,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(request.userName, style: T.bodyBold),
                            Text(
                              request.address['detail']?.toString() ?? '',
                              style: T.s,
                            ),
                          ],
                        ),
                      ),
                      const StatusPill('Sedang Dijemput', tone: Tone.violet),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: PrimaryButton(
                          label: 'WhatsApp',
                          icon: LucideIcons.messageCircle,
                          color: AppColors.merk50,
                          fg: AppColors.merk700,
                          onTap: () {},
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: PrimaryButton(
                          label: 'Buka Peta',
                          icon: LucideIcons.mapPin,
                          color: AppColors.merk50,
                          fg: AppColors.merk700,
                          onTap: () {},
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (request.photoImage.isNotEmpty && request.id != null) ...[
              PrivatePhotoCard(
                kind: 'pickup_photo',
                id: request.id!,
                title: 'Foto barang dari warga',
              ),
              const SizedBox(height: 12),
            ],
            // Input hasil timbang
            AppCard(
              child: Column(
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
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Input hasil timbang', style: T.bodyBold),
                            Text(
                              'Harga per kg terkunci sejak permintaan dikirim',
                              style: T.s,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  for (int i = 0; i < _items.length; i++) ...[
                    const SizedBox(height: 12),
                    if (i > 0) ...[const Sep(), const SizedBox(height: 12)],
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_name(i), style: T.bodyBold),
                              Text(
                                'est. ${_estimatedKg(i)} kg · ${rupiah(_price(i))}/kg',
                                style: T.s,
                              ),
                            ],
                          ),
                        ),
                        _KgInput(
                          controller: _ctrl[i],
                          onChanged: () => setState(() {}),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            // Ringkasan
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.slate100,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  _SumRow(
                    'Total dibayar ke warga',
                    rupiah(total),
                    style: T.bodyBold,
                  ),
                  const SizedBox(height: 8),
                  _SumRow(
                    'Komisi platform (5%)',
                    '− ${rupiah(komisi)}',
                    style: T.s.copyWith(color: AppColors.rose600),
                  ),
                  const SizedBox(height: 8),
                  _SumRow(
                    'Saldo setelah selesai',
                    rupiah(_saldo - komisi),
                    style: T.s.copyWith(color: AppColors.slate700),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: BottomActions(
        child: Row(
          children: [
            Expanded(
              child: OutlineButton(
                label: 'Batal',
                onTap: () => Navigator.maybePop(context),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 3,
              child: PrimaryButton(
                label: 'Kirim Hasil ke Warga',
                onTap: _saving ? () {} : _simpanHasil,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SumRow extends StatelessWidget {
  final String label;
  final String value;
  final TextStyle style;
  const _SumRow(this.label, this.value, {required this.style});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: T.s.copyWith(color: AppColors.slate600)),
        Text(value, style: style),
      ],
    );
  }
}

/// Kotak input berat (angka + "kg"), 84×40.
class _KgInput extends StatefulWidget {
  final TextEditingController controller;
  final VoidCallback onChanged;
  const _KgInput({required this.controller, required this.onChanged});

  @override
  State<_KgInput> createState() => _KgInputState();
}

class _KgInputState extends State<_KgInput> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final on = _focus.hasFocus;
    return Container(
      width: 88,
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: AppColors.putih,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: on ? AppColors.merk500 : AppColors.slate200,
          width: on ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: _focus,
              onChanged: (_) => widget.onChanged(),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textAlign: TextAlign.right,
              style: T.bodyBold,
              decoration: const InputDecoration(
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          const SizedBox(width: 4),
          Text('kg', style: T.s.copyWith(color: AppColors.slate400)),
        ],
      ),
    );
  }
}
