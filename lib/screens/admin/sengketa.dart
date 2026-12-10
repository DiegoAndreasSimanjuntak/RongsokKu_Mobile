import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/sengketa_model.dart';
import '../../models/transaksi_model.dart';
import '../../services/database_service.dart';
import '../../theme.dart';
import '../../widgets.dart';

class SengketaScreen extends StatefulWidget {
  const SengketaScreen({super.key});

  @override
  State<SengketaScreen> createState() => _SengketaScreenState();
}

class _SengketaScreenState extends State<SengketaScreen> {
  int _keputusan = 0;
  bool _sanksi = true;
  bool _loading = true;
  bool _saving = false;
  bool _initialized = false;
  SengketaModel? _sengketa;
  TransaksiModel? _permintaan;

  static const _opsi = [
    ('Pakai harga awal', 'Total dihitung ulang dengan harga terkunci'),
    ('Pakai hasil timbang', 'Pertahankan nilai yang dibayar di lokasi'),
    ('Kompromi', 'Selisih ditanggung bersama 50:50'),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _muat(ModalRoute.of(context)?.settings.arguments as SengketaModel?);
  }

  Future<void> _muat(SengketaModel? routeDispute) async {
    try {
      final disputes = await DatabaseService.instance.getSengketa();
      SengketaModel? selected;
      if (routeDispute == null) {
        selected = disputes.isEmpty ? null : disputes.first;
      } else {
        for (final item in disputes) {
          if (item.id == routeDispute.id) {
            selected = item;
            break;
          }
        }
      }
      TransaksiModel? request;
      if (selected != null) {
        final requests = await DatabaseService.instance.getTransaksi(
          filters: {'id': '${selected.requestId}'},
        );
        if (requests.isNotEmpty) request = requests.first;
      }
      if (!mounted) return;
      setState(() {
        _sengketa = selected;
        _permintaan = request;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      toast(context, 'Gagal memuat sengketa: $error');
    }
  }

  Future<void> _putuskan() async {
    final dispute = _sengketa;
    if (dispute?.id == null) {
      toast(context, 'Sengketa tidak ditemukan');
      return;
    }
    final saved = SengketaModel(
      id: dispute!.id,
      code: dispute.code,
      requestId: dispute.requestId,
      complaint: dispute.complaint,
      collectorNote: dispute.collectorNote,
      resolution: _opsi[_keputusan].$1,
      penalty: _sanksi,
      status: 'selesai',
    );
    setState(() => _saving = true);
    try {
      await DatabaseService.instance.updateSengketa(dispute.id!, saved);
      if (!mounted) return;
      setState(() => _sengketa = saved);
      toast(context, 'Keputusan sengketa berhasil disimpan');
    } catch (error) {
      if (mounted) toast(context, 'Gagal memutuskan sengketa: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dispute = _sengketa;
    final request = _permintaan;
    final items = request?.items ?? const <Map<String, dynamic>>[];
    final totalAwal = request?.estimatedTotal ?? 0;
    final totalFinal = request?.finalTotal ?? totalAwal;
    return Scaffold(
      appBar: subBar(
        dispute?.code ?? 'Sengketa',
        'Atas permintaan ${request?.code ?? ''}',
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : dispute == null
          ? const EmptyState(
              icon: LucideIcons.triangleAlert,
              title: 'Tidak ada sengketa',
              subtitle: 'Sengketa yang diajukan akan muncul di sini.',
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Aduan warga
                AppCard(
                  color: AppColors.rose50,
                  borderColor: AppColors.rose100,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            LucideIcons.triangleAlert,
                            size: 16,
                            color: AppColors.rose600,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              dispute.complaint,
                              style: T.bodyBold.copyWith(
                                color: AppColors.rose700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        dispute.complaint,
                        style: T.s.copyWith(
                          color: AppColors.slate700,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '— ${request?.userName ?? 'Warga'}',
                        style: T.xs.copyWith(color: AppColors.rose600),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // Catatan pengepul
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Catatan pengepul · ${request?.collectorName ?? 'Pengepul'}',
                        style: T.s,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        dispute.collectorNote.isEmpty
                            ? 'Tidak ada catatan dari pengepul.'
                            : dispute.collectorNote,
                        style: T.bodyBold,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // Tabel harga
                AppCard(
                  child: Column(
                    children: [
                      const _Baris(
                        'Item',
                        'Dikunci',
                        'Di lokasi',
                        header: true,
                      ),
                      const SizedBox(height: 10),
                      const Sep(),
                      const SizedBox(height: 10),
                      for (final item in items) ...[
                        _Baris(
                          '${item['name'] ?? 'Barang'} · ${item['weight_kg'] ?? 0} kg',
                          rupiah(
                            int.tryParse(item['price']?.toString() ?? '') ?? 0,
                          ),
                          rupiah(
                            int.tryParse(
                                  item['final_price']?.toString() ?? '',
                                ) ??
                                int.tryParse(item['price']?.toString() ?? '') ??
                                0,
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      const SizedBox(height: 10),
                      const Sep(),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Selisih ke warga',
                            style: T.s.copyWith(color: AppColors.slate600),
                          ),
                          Text(
                            rupiah((totalAwal - totalFinal).abs()),
                            style: T.m.copyWith(color: AppColors.rose600),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const FieldLabel('Keputusan'),
                const SizedBox(height: 8),
                for (int i = 0; i < _opsi.length; i++) ...[
                  AppCard(
                    onTap: () => setState(() => _keputusan = i),
                    color: i == _keputusan ? AppColors.merk50 : AppColors.putih,
                    borderColor: i == _keputusan
                        ? AppColors.merk500
                        : AppColors.slate200,
                    borderWidth: i == _keputusan ? 1.5 : 1,
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.putih,
                            border: Border.all(
                              color: i == _keputusan
                                  ? AppColors.merk600
                                  : AppColors.slate300,
                              width: i == _keputusan ? 6 : 1.5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_opsi[i].$1, style: T.bodyBold),
                              Text(_opsi[i].$2, style: T.s),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ),
      bottomNavigationBar: BottomActions(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTap: () => setState(() => _sanksi = !_sanksi),
              child: Row(
                children: [
                  Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: _sanksi ? AppColors.rose600 : AppColors.putih,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: _sanksi ? AppColors.rose600 : AppColors.slate300,
                        width: 1.5,
                      ),
                    ),
                    child: _sanksi
                        ? const Icon(
                            LucideIcons.check,
                            size: 12,
                            color: AppColors.putih,
                          )
                        : null,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Beri sanksi peringatan ke pengepul',
                    style: T.s.copyWith(color: AppColors.slate700),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            PrimaryButton(
              label: 'Putuskan Sengketa',
              onTap: _saving ? () {} : _putuskan,
            ),
          ],
        ),
      ),
    );
  }
}

class _Baris extends StatelessWidget {
  final String item;
  final String dikunci;
  final String lokasi;
  final bool header;
  const _Baris(this.item, this.dikunci, this.lokasi, {this.header = false});

  @override
  Widget build(BuildContext context) {
    final base = header ? T.xs.copyWith(color: AppColors.slate500) : T.bodyBold;
    return Row(
      children: [
        Expanded(flex: 5, child: Text(item, style: base)),
        Expanded(
          flex: 3,
          child: Text(
            dikunci,
            textAlign: TextAlign.right,
            style: header ? base : T.s.copyWith(color: AppColors.slate600),
          ),
        ),
        Expanded(
          flex: 3,
          child: Text(
            lokasi,
            textAlign: TextAlign.right,
            style: header ? base : T.label.copyWith(color: AppColors.rose600),
          ),
        ),
      ],
    );
  }
}
