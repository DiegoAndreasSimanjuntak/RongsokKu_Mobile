import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../routes.dart';
import '../../theme.dart';
import '../../widgets.dart';
import '../../models/transaksi_model.dart';
import '../../services/database_service.dart';
import '../../models/sengketa_model.dart';
import '../../utils/pickup_ui_logic.dart';
import '../../widgets/sengketa_status_info.dart';
import 'shell.dart';

class PengepulMasuk extends StatefulWidget {
  const PengepulMasuk({super.key});

  @override
  State<PengepulMasuk> createState() => _PengepulMasukState();
}

class _PengepulMasukState extends State<PengepulMasuk> {
  int _tab = 0;
  List<TransaksiModel> _requests = [];
  Map<int, SengketaModel> _disputes = {};
  bool _loading = true;
  final Set<int> _busyRequests = {};

  static const _tabNames = ['Baru', 'Jadwal', 'Jemput', 'Riwayat'];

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
      final collectors = await DatabaseService.instance.getPengepul(
        filters: {'user_id': '$userId'},
      );
      if (collectors.isEmpty || collectors.first.id == null) {
        throw const DatabaseException('Profil pengepul belum tersedia.');
      }
      final requests = await DatabaseService.instance.getTransaksi(
        filters: {'collector_id': '${collectors.first.id}'},
      );
      final disputedRequests = requests
          .where(
            (request) =>
                request.id != null &&
                (request.status == 'ditimbang' || request.status == 'selesai'),
          )
          .toList();
      final disputeLists = await Future.wait(
        disputedRequests.map(
          (request) =>
              DatabaseService.instance.getSengketaForRequest(request.id!),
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
        _requests = requests;
        _disputes = disputes;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      toast(context, 'Gagal memuat permintaan masuk: $error');
    }
  }

  List<TransaksiModel> get _shown {
    return _requestsFor(_tab);
  }

  List<TransaksiModel> _requestsFor(int tab) {
    return _requests
        .where((request) => requestMatchesCollectorTab(tab, request.status))
        .toList();
  }

  int _countFor(int tab) => _requestsFor(tab).length;

  Future<void> _jalankanAksi(
    TransaksiModel request,
    String action, {
    String? reason,
  }) async {
    if (request.id == null || _busyRequests.contains(request.id)) return;
    setState(() => _busyRequests.add(request.id!));
    try {
      await DatabaseService.instance.pickupAction(
        request.id!,
        action,
        body: action == 'reject' ? {'reason': reason} : const {},
      );
      if (!mounted) return;
      toast(context, switch (action) {
        'accept' => 'Permintaan berhasil diterima',
        'reject' => 'Permintaan ditolak',
        'pickup' => 'Penjemputan dimulai',
        _ => 'Status permintaan diperbarui',
      });
      await _muat();
    } catch (error) {
      if (!mounted) return;
      if (error is DatabaseException && error.statusCode == 409) {
        toast(context, 'Permintaan sudah diambil pengepul lain');
      } else {
        toast(context, 'Gagal memperbarui permintaan: $error');
      }
    } finally {
      if (mounted) setState(() => _busyRequests.remove(request.id));
    }
  }

  Future<void> _tolak(TransaksiModel request) async {
    final reason = await askReasonDialog(
      context,
      title: 'Tolak permintaan',
      confirm: 'Tolak',
    );
    if (reason == null || !mounted) return;
    await _jalankanAksi(request, 'reject', reason: reason);
  }

  Future<void> _bukaPermintaan(TransaksiModel request) async {
    await Navigator.pushNamed(context, R.timbang, arguments: request);
    if (mounted) await _muat();
  }

  (String, Tone) _status(String status) => switch (status) {
    'menunggu' => ('Menunggu Respons', Tone.orange),
    'dijadwalkan' => ('Dijadwalkan', Tone.sky),
    'dijemput' => ('Sedang Dijemput', Tone.sky),
    'ditimbang' => ('Menunggu konfirmasi warga', Tone.violet),
    'dibatalkan' => ('Dibatalkan', Tone.slate),
    _ => ('Selesai', Tone.merk),
  };

  String _tanggal(String value) {
    final date = DateTime.tryParse(value);
    if (date == null) return value;
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    return '${date.day} ${months[date.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: panelBar('Permintaan Masuk', 'Kelola penjemputan'),
      bottomNavigationBar: pengepulNav(context, 1),
      body: RefreshIndicator(
        onRefresh: _muat,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.slate100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  for (int i = 0; i < _tabNames.length; i++)
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _tab = i),
                        child: Container(
                          height: 36,
                          decoration: BoxDecoration(
                            color: i == _tab
                                ? AppColors.putih
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(9),
                            boxShadow: i == _tab
                                ? const [
                                    BoxShadow(
                                      color: Color(0x140F172A),
                                      blurRadius: 3,
                                      offset: Offset(0, 1),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                _tabNames[i],
                                style: T.label.copyWith(
                                  color: i == _tab
                                      ? AppColors.slate900
                                      : AppColors.slate500,
                                ),
                              ),
                              if (_countFor(i) > 0) ...[
                                const SizedBox(width: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: i == _tab
                                        ? AppColors.merk600
                                        : AppColors.slate200,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '${_countFor(i)}',
                                    style: T.xs.copyWith(
                                      color: i == _tab
                                          ? AppColors.putih
                                          : AppColors.slate600,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_shown.isEmpty)
              const EmptyState(
                icon: LucideIcons.inbox,
                title: 'Tidak ada permintaan',
                subtitle: 'Permintaan dengan status ini akan muncul di sini.',
              )
            else
              for (final request in _shown) ...[
                Builder(
                  builder: (context) {
                    final (status, tone) = _status(request.status);
                    final weight = request.items.fold<double>(
                      0,
                      (sum, item) =>
                          sum +
                          (double.tryParse(
                                item['weight_kg']?.toString() ?? '',
                              ) ??
                              0),
                    );
                    final hasFinalWeight =
                        request.status == 'ditimbang' ||
                        request.status == 'selesai';
                    final displayedWeight = hasFinalWeight
                        ? request.finalWeight ?? weight
                        : weight;
                    final displayedTotal = hasFinalWeight
                        ? request.finalTotal ?? request.estimatedTotal
                        : request.estimatedTotal;
                    final dispute = request.id == null
                        ? null
                        : _disputes[request.id];
                    return Column(
                      children: [
                        RequestCard(
                          code: request.code,
                          status: status,
                          tone: tone,
                          title: request.userName,
                          schedule:
                              '${_tanggal(request.pickupDate)} · ${request.timeSlot}',
                          summary:
                              '${request.items.length} jenis · ${hasFinalWeight ? '' : '±'}${displayedWeight.toStringAsFixed(1)} kg',
                          amount:
                              '${hasFinalWeight ? '' : '± '}${rupiah(displayedTotal)}',
                          onTap: null,
                        ),
                        if (request.status == 'menunggu' ||
                            request.status == 'dijadwalkan' ||
                            request.status == 'dijemput') ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              if (request.status == 'menunggu') ...[
                                Expanded(
                                  child: OutlineButton(
                                    label: 'Tolak',
                                    onTap: _busyRequests.contains(request.id)
                                        ? () {}
                                        : () => _tolak(request),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 2,
                                  child: PrimaryButton(
                                    label: 'Terima & Jadwalkan',
                                    onTap: _busyRequests.contains(request.id)
                                        ? () {}
                                        : () =>
                                              _jalankanAksi(request, 'accept'),
                                  ),
                                ),
                              ] else
                                Expanded(
                                  child: PrimaryButton(
                                    label: request.status == 'dijadwalkan'
                                        ? 'Mulai Jemput'
                                        : 'Input Timbang',
                                    onTap: _busyRequests.contains(request.id)
                                        ? () {}
                                        : request.status == 'dijadwalkan'
                                        ? () => _jalankanAksi(request, 'pickup')
                                        : () => _bukaPermintaan(request),
                                  ),
                                ),
                            ],
                          ),
                        ],
                        if (dispute != null) ...[
                          const SizedBox(height: 8),
                          SengketaStatusInfo(sengketa: dispute),
                        ],
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
              ],
            const InfoBox(
              icon: LucideIcons.clock,
              text: 'Respons dalam 24 jam menjaga skor tingkat penerimaanmu.',
              bg: AppColors.sky50,
              fg: AppColors.sky700,
            ),
          ],
        ),
      ),
    );
  }
}
