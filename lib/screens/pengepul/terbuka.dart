import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/barang_model.dart';
import '../../models/transaksi_model.dart';
import '../../services/database_service.dart';
import '../../theme.dart';
import '../../widgets.dart';
import 'shell.dart';

class TerbukaScreen extends StatefulWidget {
  const TerbukaScreen({super.key});

  @override
  State<TerbukaScreen> createState() => _TerbukaScreenState();
}

class _TerbukaScreenState extends State<TerbukaScreen> {
  int _filter = 0;
  final List<TransaksiModel> _requests = [];
  final Map<int, String> _categories = {};
  int _collectorId = 0;
  bool _loading = true;
  final Set<int> _busy = {};

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    try {
      final userId = DatabaseService.instance.currentUser?.id;
      if (userId == null) {
        throw const DatabaseException('Silakan masuk sebagai pengepul.');
      }
      final collectors = await DatabaseService.instance.getPengepul(
        filters: {'user_id': '$userId'},
      );
      if (collectors.isEmpty || collectors.first.id == null) {
        throw const DatabaseException('Profil pengepul belum tersedia.');
      }
      final collectorId = collectors.first.id!;
      final data = await Future.wait([
        DatabaseService.instance.getTransaksi(
          filters: {'collector_id': '$collectorId'},
        ),
        DatabaseService.instance.getBarang(),
      ]);
      final requests = data[0] as List<TransaksiModel>;
      final materials = data[1] as List<BarangModel>;
      if (!mounted) return;
      setState(() {
        _collectorId = collectorId;
        _requests
          ..clear()
          ..addAll(requests.where((request) => request.status == 'menunggu'));
        _categories
          ..clear()
          ..addEntries(
            materials.map((item) => MapEntry(item.id!, item.category)),
          );
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      toast(context, 'Gagal memuat permintaan terbuka: $error');
    }
  }

  List<TransaksiModel> get _shown => _requests.where((request) {
    if (_filter == 0) return true;
    final category = const [
      'Kertas',
      'Plastik',
      'Logam',
      'Elektronik',
    ][_filter - 1];
    return request.items.any((item) {
      final id = int.tryParse(item['material_id']?.toString() ?? '');
      return _categories[id] == category;
    });
  }).toList();

  Future<void> _ambil(TransaksiModel request) async {
    if (request.id == null || _busy.contains(request.id)) return;
    setState(() => _busy.add(request.id!));
    try {
      final balance = await DatabaseService.instance.getCollectorBalance(
        _collectorId,
      );
      if (!mounted) return;
      if (!collectorCanAcceptRequests(balance)) {
        toast(
          context,
          'Saldo deposit minimal ${rupiah(minimumCollectorDeposit)} untuk menerima permintaan.',
        );
        return;
      }
      final updated = TransaksiModel(
        id: request.id,
        code: request.code,
        userId: request.userId,
        collectorId: request.collectorId,
        collectorName: request.collectorName,
        userName: request.userName,
        status: 'dijadwalkan',
        pickupDate: request.pickupDate,
        timeSlot: request.timeSlot,
        address: request.address,
        notes: request.notes,
        cancelReason: request.cancelReason,
        items: request.items,
        scheduledAt: request.scheduledAt,
        pickedAt: request.pickedAt,
        weighedAt: request.weighedAt,
        completedAt: request.completedAt,
        cancelledBy: request.cancelledBy,
        estimatedWeight: request.estimatedWeight,
        estimatedTotal: request.estimatedTotal,
        photoImage: request.photoImage,
      );
      await DatabaseService.instance.updateTransaksi(request.id!, updated);
      if (!mounted) return;
      toast(context, 'Permintaan ${request.code} diterima');
      await _muat();
    } catch (error) {
      if (mounted) toast(context, 'Gagal mengambil permintaan: $error');
    } finally {
      if (mounted) setState(() => _busy.remove(request.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: panelBar('Permintaan Terbuka', 'Siapa cepat, dia dapat'),
      bottomNavigationBar: pengepulNav(context, 2),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const InfoBox(
            icon: LucideIcons.zap,
            title: 'Permintaan tanpa pengepul tujuan',
            text:
                'Warga di radius 5 km menyiarkan barangnya. Ambil sebelum '
                'lapak lain.',
            textColor: AppColors.slate600,
          ),
          const SizedBox(height: 12),
          FilterChips(
            items: const ['Semua', 'Kertas', 'Plastik', 'Logam', 'Elektronik'],
            selected: _filter,
            onSelected: (i) => setState(() => _filter = i),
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
              title: 'Tidak ada permintaan terbuka',
              subtitle: 'Permintaan baru akan muncul di halaman ini.',
            )
          else
            for (final request in _shown) ...[
              _OpenCard(
                code: request.code,
                ago: '${request.pickupDate} · ${request.timeSlot}',
                place: request.address['detail']?.toString() ?? 'Alamat warga',
                tags: request.items
                    .map(
                      (item) =>
                          '${item['name'] ?? 'Barang'} ±${item['weight_kg'] ?? 0} kg',
                    )
                    .toList(),
                value: '± ${rupiah(request.estimatedTotal)}',
                onTake: _busy.contains(request.id)
                    ? () {}
                    : () => _ambil(request),
              ),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }
}

class _OpenCard extends StatelessWidget {
  final String code;
  final String ago;
  final String place;
  final List<String> tags;
  final String value;
  final VoidCallback onTake;
  const _OpenCard({
    required this.code,
    required this.ago,
    required this.place,
    required this.tags,
    required this.value,
    required this.onTake,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  code,
                  style: T.label.copyWith(color: AppColors.slate500),
                ),
              ),
              const Icon(
                LucideIcons.clock,
                size: 13,
                color: AppColors.slate500,
              ),
              const SizedBox(width: 4),
              Text(ago, style: T.s),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                LucideIcons.mapPin,
                size: 16,
                color: AppColors.merk600,
              ),
              const SizedBox(width: 6),
              Expanded(child: Text(place, style: T.bodyBold)),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final t in tags)
                Pill(
                  t,
                  bg: AppColors.slate100,
                  fg: AppColors.slate600,
                  fontSize: 10,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          const Sep(),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Estimasi nilai', style: T.s),
                    Text(value, style: T.m.copyWith(color: AppColors.nilai700)),
                  ],
                ),
              ),
              PrimaryButton(
                label: 'Ambil Permintaan',
                expand: false,
                onTap: onTake,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
