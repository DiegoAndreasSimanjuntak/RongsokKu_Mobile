import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../routes.dart';
import '../../theme.dart';
import '../../widgets.dart';
import '../../models/barang_model.dart';
import '../../models/address_model.dart';
import '../../models/pengepul_model.dart';
import '../../models/transaksi_model.dart';
import '../../services/database_service.dart';

const _langkah = ['Pilih Pengepul', 'Barang', 'Alamat & Jadwal'];

// ═════════════════════ Langkah 1 — Pilih Pengepul ═════════════════════

class Ajukan1Screen extends StatefulWidget {
  const Ajukan1Screen({super.key});

  @override
  State<Ajukan1Screen> createState() => _Ajukan1State();
}

class _Ajukan1State extends State<Ajukan1Screen> {
  int _tab = 0;
  int _pilih = 0;
  List<PengepulModel> _lapak = [];
  bool _loading = true;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _muat(ModalRoute.of(context)?.settings.arguments as PengepulModel?);
  }

  Future<void> _muat(PengepulModel? initialCollector) async {
    try {
      final items = await DatabaseService.instance.getPengepul(
        filters: const {'is_verified': '1'},
      );
      if (!mounted) return;
      setState(() {
        _lapak = items;
        _loading = false;
        final initialIndex = items.indexWhere(
          (item) => item.id == initialCollector?.id,
        );
        _pilih = initialIndex < 0 ? 0 : initialIndex;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      toast(context, 'Gagal memuat pengepul: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: subBar('Ajukan Penjemputan', 'Langkah 1 dari 3'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const StepIndicator(current: 1, labels: _langkah),
          const SizedBox(height: 12),
          _Segmented(
            items: const ['Pilih pengepul', 'Permintaan terbuka'],
            selected: _tab,
            onChanged: (i) => setState(() => _tab = i),
          ),
          const SizedBox(height: 12),
          Text(
            _tab == 0
                ? 'Pengepul terdekat dari Adiarsa Timur, urut jarak. Harga yang '
                      'tampil adalah harga beli lapak saat ini.'
                : 'Ajukan tanpa memilih pengepul; permintaan dapat diambil pengepul terverifikasi.',
            style: T.s,
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_tab == 0 && _lapak.isEmpty)
            const EmptyState(
              icon: LucideIcons.store,
              title: 'Belum ada pengepul tersedia',
              subtitle: 'Coba lagi setelah ada lapak terverifikasi.',
            )
          else if (_tab == 0)
            for (int i = 0; i < _lapak.length; i++) ...[
              _LapakOption(
                data: _lapak[i],
                selected: _pilih == i,
                onTap: () => setState(() => _pilih = i),
              ),
              const SizedBox(height: 12),
            ],
          if (_tab == 1)
            const InfoBox(
              icon: LucideIcons.info,
              text:
                  'Pengepul yang mengambil akan menjemput; harga dikunci sesuai indeks.',
            ),
        ],
      ),
      bottomNavigationBar: BottomActions(
        child: PrimaryButton(
          label: 'Lanjut ke Barang',
          onTap: _tab == 0 && _lapak.isEmpty
              ? () => toast(context, 'Pilih pengepul sebelum melanjutkan')
              : () => Navigator.pushNamed(
                  context,
                  R.a2,
                  arguments: _tab == 0 ? _lapak[_pilih] : null,
                ),
        ),
      ),
    );
  }
}

class _LapakOption extends StatelessWidget {
  final PengepulModel data;
  final bool selected;
  final VoidCallback onTap;
  const _LapakOption({
    required this.data,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      color: selected ? AppColors.merk50 : AppColors.putih,
      borderColor: selected ? AppColors.merk500 : AppColors.slate200,
      borderWidth: selected ? 1.5 : 1,
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Radio(selected),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: Text(data.name, style: T.bodyBold)),
                    const SizedBox(width: 4),
                    const VerifiedBadge(),
                  ],
                ),
                const SizedBox(height: 4),
                _JarakRating(data.distanceKm, data.rating),
                const SizedBox(height: 4),
                Text(
                  data.acceptedCategories.join(' · '),
                  style: T.s.copyWith(color: AppColors.nilai700),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Radio extends StatelessWidget {
  final bool on;
  const _Radio(this.on);
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 20,
      height: 20,
      margin: const EdgeInsets.only(top: 1),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: on ? AppColors.merk600 : AppColors.slate300,
          width: on ? 6 : 1.5,
        ),
        color: AppColors.putih,
      ),
    );
  }
}

class _JarakRating extends StatelessWidget {
  final double jarak;
  final double rating;
  const _JarakRating(this.jarak, this.rating);
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(LucideIcons.mapPin, size: 13, color: AppColors.slate500),
        const SizedBox(width: 3),
        Text('${jarak.toStringAsFixed(1)} km', style: T.s),
        const SizedBox(width: 10),
        const Icon(LucideIcons.star, size: 13, color: AppColors.nilai500),
        const SizedBox(width: 3),
        Text(rating.toStringAsFixed(1), style: T.s),
      ],
    );
  }
}

class _Segmented extends StatelessWidget {
  final List<String> items;
  final int selected;
  final ValueChanged<int> onChanged;
  const _Segmented({
    required this.items,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.slate100,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (int i = 0; i < items.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(i),
                child: Container(
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == selected ? AppColors.putih : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    boxShadow: i == selected
                        ? const [
                            BoxShadow(
                              color: Color(0x140F172A),
                              blurRadius: 3,
                              offset: Offset(0, 1),
                            ),
                          ]
                        : null,
                  ),
                  child: Text(
                    items[i],
                    style: T.label.copyWith(
                      color: i == selected
                          ? AppColors.slate900
                          : AppColors.slate500,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ═════════════════════════ Langkah 2 — Barang ═════════════════════════

class Ajukan2Screen extends StatefulWidget {
  const Ajukan2Screen({super.key});

  @override
  State<Ajukan2Screen> createState() => _Ajukan2State();
}

class _Ajukan2State extends State<Ajukan2Screen> {
  int _kategori = 0;
  PengepulModel? _collector;
  List<BarangModel> _barang = [];
  final _qty = <int, int>{};
  final _prices = <int, int>{};
  bool _initialized = false;
  bool _loading = true;

  int get _totalKg => _qty.values.fold(0, (a, b) => a + b);
  int get _estimasi =>
      _barang.fold(0, (a, b) => a + (_qty[b.id] ?? 0) * _price(b));
  List<String> get _categories =>
      _barang.map((item) => item.category).toSet().toList()..sort();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _collector = ModalRoute.of(context)?.settings.arguments as PengepulModel?;
    _muat();
  }

  Future<void> _muat() async {
    try {
      final service = DatabaseService.instance;
      final materials = await service.getBarang();
      final collectorId = _collector?.id;
      final prices = collectorId == null
          ? <dynamic>[]
          : await service.getHargaPengepul(
              filters: {'collector_id': '$collectorId'},
            );
      if (!mounted) return;
      setState(() {
        _barang = materials.where((item) => item.id != null).toList();
        for (final item in materials) {
          if (item.id != null) _qty[item.id!] = 0;
        }
        for (final price in prices) {
          _prices[price.materialId] = price.price;
        }
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      toast(context, 'Gagal memuat barang dan harga: $error');
    }
  }

  int _price(BarangModel item) => _prices[item.id] ?? item.indexPrice;

  void _lanjut() {
    final selected = _barang
        .where((item) => item.id != null && (_qty[item.id] ?? 0) > 0)
        .map(
          (item) => {
            'material_id': item.id,
            'name': item.name,
            'emoji': item.emoji,
            'price': _price(item),
            'weight_kg': _qty[item.id],
          },
        )
        .toList();
    if (selected.isEmpty) {
      toast(context, 'Pilih setidaknya satu barang');
      return;
    }
    Navigator.pushNamed(
      context,
      R.a3,
      arguments: {'collector': _collector, 'items': selected},
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories = _categories;
    final shown = _barang
        .where(
          (item) =>
              categories.isNotEmpty &&
              item.category ==
                  categories[_kategori.clamp(0, categories.length - 1).toInt()],
        )
        .toList();
    return Scaffold(
      appBar: subBar('Ajukan Penjemputan', 'Langkah 2 dari 3'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const StepIndicator(current: 2, labels: _langkah),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.merk50,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  _collector == null ? LucideIcons.radio : LucideIcons.store,
                  size: 16,
                  color: AppColors.merk700,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _collector == null
                        ? 'Permintaan terbuka'
                        : '${_collector!.name} · ${_collector!.distanceKm.toStringAsFixed(1)} km',
                    style: T.label.copyWith(color: AppColors.merk800),
                  ),
                ),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Text(
                    'Ganti',
                    style: T.label.copyWith(color: AppColors.merk700),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (categories.isNotEmpty)
            FilterChips(
              items: categories,
              selected: _kategori.clamp(0, categories.length - 1).toInt(),
              onSelected: (i) => setState(() => _kategori = i),
            ),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (shown.isEmpty)
            const EmptyState(
              icon: LucideIcons.package,
              title: 'Barang belum tersedia',
              subtitle: 'Belum ada data barang untuk kategori ini.',
            )
          else
            for (final item in shown) ...[
              _BarangRow(
                emoji: item.emoji,
                name: item.name,
                price: _price(item),
                referencePrice: _collector == null,
                qty: _qty[item.id] ?? 0,
                onChanged: (value) => setState(() => _qty[item.id!] = value),
              ),
              const SizedBox(height: 12),
            ],
          InfoBox(
            icon: LucideIcons.info,
            text: _collector == null
                ? 'Harga acuan (indeks). Harga dikunci sesuai indeks saat permintaan dikirim.'
                : 'Harga dikunci saat permintaan dikirim. Berat final '
                      'mengikuti hasil timbang di tempat.',
          ),
        ],
      ),
      bottomNavigationBar: BottomActions(
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Estimasi · $_totalKg kg', style: T.s),
                  Text(
                    rupiah(_estimasi),
                    style: T.l.copyWith(color: AppColors.nilai700),
                  ),
                ],
              ),
            ),
            PrimaryButton(label: 'Lanjut', expand: false, onTap: _lanjut),
          ],
        ),
      ),
    );
  }
}

class _BarangRow extends StatelessWidget {
  final String emoji;
  final String name;
  final int price;
  final bool referencePrice;
  final int qty;
  final ValueChanged<int> onChanged;
  const _BarangRow({
    required this.emoji,
    required this.name,
    required this.price,
    this.referencePrice = false,
    required this.qty,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final active = qty > 0;
    return AppCard(
      borderColor: active ? AppColors.merk200 : AppColors.slate200,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          EmojiTile(emoji),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: T.bodyBold),
                const SizedBox(height: 2),
                Text(
                  referencePrice
                      ? 'Harga acuan (indeks)'
                      : '${rupiah(price)} /kg',
                  style: T.s.copyWith(color: AppColors.nilai700),
                ),
                if (referencePrice) Text('${rupiah(price)} /kg', style: T.s),
              ],
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: AppColors.putih,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.slate200),
            ),
            clipBehavior: Clip.antiAlias,
            child: Row(
              children: [
                _StepBtn('−', onTap: () => onChanged(qty > 0 ? qty - 1 : 0)),
                SizedBox(
                  width: 52,
                  height: 34,
                  child: Center(
                    child: Text(
                      '$qty kg',
                      style: T.label.copyWith(color: AppColors.slate700),
                    ),
                  ),
                ),
                _StepBtn('+', filled: active, onTap: () => onChanged(qty + 1)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StepBtn extends StatelessWidget {
  final String text;
  final bool filled;
  final VoidCallback onTap;
  const _StepBtn(this.text, {this.filled = false, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        width: 32,
        height: 34,
        alignment: Alignment.center,
        color: filled ? AppColors.merk600 : Colors.transparent,
        child: Text(
          text,
          style: T.bodyBold.copyWith(
            color: filled ? AppColors.putih : AppColors.slate700,
          ),
        ),
      ),
    );
  }
}

// ═════════════════════ Langkah 3 — Alamat & Jadwal ═════════════════════

class Ajukan3Screen extends StatefulWidget {
  const Ajukan3Screen({super.key});

  @override
  State<Ajukan3Screen> createState() => _Ajukan3State();
}

class _Ajukan3State extends State<Ajukan3Screen> {
  final DateTime _tanggalHariIni = DateUtils.dateOnly(DateTime.now());
  int _hari = 2;
  int _jam = 1;
  int _alamat = 0;
  final _catatan = TextEditingController();
  final List<AddressModel> _addresses = [];
  PengepulModel? _collector;
  List<Map<String, dynamic>> _items = [];
  bool _initialized = false;
  bool _loading = true;
  File? _photoImage;
  bool _pickingPhoto = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map) {
      _collector = args['collector'] as PengepulModel?;
      final items = args['items'];
      if (items is List) {
        _items = items
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      }
    }
    _muatAlamat();
  }

  @override
  void dispose() {
    _catatan.dispose();
    super.dispose();
  }

  Future<void> _muatAlamat() async {
    final userId = DatabaseService.instance.currentUser?.id;
    if (userId == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final addresses = await DatabaseService.instance.getAddresses(
        filters: {'user_id': '$userId'},
      );
      if (!mounted) return;
      setState(() {
        _addresses
          ..clear()
          ..addAll(addresses);
        final primary = _addresses.indexWhere((item) => item.isPrimary);
        _alamat = primary < 0 ? 0 : primary;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      toast(context, 'Gagal memuat alamat: $error');
    }
  }

  String _addressDetail(AddressModel address) =>
      '${address.detail}, ${address.kelurahan}, ${address.kecamatan}';

  Future<void> _pilihAlamat() async {
    if (_addresses.isEmpty) {
      toast(context, 'Tambahkan alamat penjemputan di profil terlebih dahulu');
      return;
    }
    final r = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: AppColors.putih,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Pilih alamat jemput', style: T.m),
              const SizedBox(height: 12),
              for (int i = 0; i < _addresses.length; i++) ...[
                AppCard(
                  onTap: () => Navigator.pop(ctx, i),
                  color: i == _alamat ? AppColors.merk50 : AppColors.putih,
                  borderColor: i == _alamat
                      ? AppColors.merk500
                      : AppColors.slate200,
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const Icon(
                        LucideIcons.mapPin,
                        size: 18,
                        color: AppColors.merk600,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_addresses[i].label, style: T.bodyBold),
                            Text(_addressDetail(_addresses[i]), style: T.s),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 4),
              OutlineButton(
                label: 'Kelola Alamat',
                icon: LucideIcons.settings2,
                color: AppColors.merk700,
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.pushNamed(context, R.wProfil);
                },
              ),
            ],
          ),
        ),
      ),
    );
    if (r != null) setState(() => _alamat = r);
  }

  Future<void> _kirimPermintaan() async {
    final user = DatabaseService.instance.currentUser;
    if (user?.id == null) {
      toast(context, 'Masuk sebelum mengirim permintaan');
      return;
    }
    if (_addresses.isEmpty || _items.isEmpty) {
      toast(context, 'Lengkapi barang dan alamat penjemputan terlebih dahulu');
      return;
    }
    final address = _addresses[_alamat.clamp(0, _addresses.length - 1).toInt()];
    final totalWeight = _items.fold<double>(
      0,
      (total, item) =>
          total + (num.tryParse(item['weight_kg']?.toString() ?? '') ?? 0),
    );
    final total = _items.fold<int>(
      0,
      (sum, item) =>
          sum +
          ((num.tryParse(item['weight_kg']?.toString() ?? '') ?? 0) *
                  (num.tryParse(item['price']?.toString() ?? '') ?? 0))
              .round(),
    );
    final date = _tanggalHariIni.add(Duration(days: _hari + 1));
    final dateOnly =
        '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    try {
      await DatabaseService.instance.createTransaksi(
        TransaksiModel(
          code: '',
          userId: user!.id!,
          collectorId: _collector?.id,
          status: 'menunggu',
          pickupDate: dateOnly,
          timeSlot: _jamList[_jam],
          address: {
            'label': address.label,
            'detail': address.detail,
            'kelurahan': address.kelurahan,
            'kecamatan': address.kecamatan,
            'patokan': address.patokan,
          },
          notes: _catatan.text.trim(),
          items: _items,
          estimatedWeight: totalWeight,
          estimatedTotal: total,
        ),
        photoImage: _photoImage,
      );
      if (!mounted) return;
      toast(context, 'Permintaan berhasil dikirim');
      final nav = Navigator.of(context);
      nav.popUntil((r) => r.settings.name == R.wDash || r.isFirst);
      nav.pushNamed(R.wPermintaan);
    } catch (error) {
      if (mounted) toast(context, 'Gagal mengirim permintaan: $error');
    }
  }

  Future<void> _pilihFotoBarang() async {
    if (_pickingPhoto) return;
    setState(() => _pickingPhoto = true);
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
      setState(() => _photoImage = file);
    } on PlatformException catch (error) {
      if (mounted) toast(context, 'Gagal memilih foto: ${error.message}');
    } on FileSystemException catch (error) {
      if (mounted) toast(context, 'Gagal membaca foto: ${error.message}');
    } finally {
      if (mounted) setState(() => _pickingPhoto = false);
    }
  }

  static const _namaHari = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
  static const _jamList = [
    '07.00–09.00',
    '09.00–11.00',
    '13.00–15.00',
    '15.00–17.00',
  ];

  @override
  Widget build(BuildContext context) {
    final tanggalJemput = List.generate(
      5,
      (index) => _tanggalHariIni.add(Duration(days: index + 1)),
    );
    final estimatedWeight = _items.fold<double>(
      0,
      (sum, item) =>
          sum + (num.tryParse(item['weight_kg']?.toString() ?? '') ?? 0),
    );
    final estimatedTotal = _items.fold<int>(
      0,
      (sum, item) =>
          sum +
          ((num.tryParse(item['weight_kg']?.toString() ?? '') ?? 0) *
                  (num.tryParse(item['price']?.toString() ?? '') ?? 0))
              .round(),
    );
    return Scaffold(
      appBar: subBar('Ajukan Penjemputan', 'Langkah 3 dari 3'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const StepIndicator(current: 3, labels: _langkah),
          const SizedBox(height: 12),
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      LucideIcons.mapPin,
                      size: 18,
                      color: AppColors.merk600,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _addresses.isEmpty
                            ? 'Alamat jemput belum tersedia'
                            : 'Alamat jemput · ${_addresses[_alamat.clamp(0, _addresses.length - 1).toInt()].label}',
                        style: T.bodyBold,
                      ),
                    ),
                    GestureDetector(
                      onTap: _pilihAlamat,
                      child: Text(
                        'Ubah',
                        style: T.label.copyWith(color: AppColors.merk700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _addresses.isEmpty
                      ? 'Tambahkan alamat lewat menu profil.'
                      : _addressDetail(
                          _addresses[_alamat
                              .clamp(0, _addresses.length - 1)
                              .toInt()],
                        ),
                  style: T.s.copyWith(color: AppColors.slate600),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const FieldLabel('Tanggal jemput'),
          const SizedBox(height: 8),
          Row(
            children: [
              for (int i = 0; i < tanggalJemput.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _hari = i),
                    child: Container(
                      height: 60,
                      decoration: BoxDecoration(
                        color: i == _hari ? AppColors.merk600 : AppColors.putih,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: i == _hari
                              ? AppColors.merk600
                              : AppColors.slate200,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            _namaHari[tanggalJemput[i].weekday - 1],
                            style: T.s.copyWith(
                              color: i == _hari
                                  ? AppColors.merk100
                                  : AppColors.slate500,
                            ),
                          ),
                          Text(
                            '${tanggalJemput[i].day}',
                            style: T.m.copyWith(
                              color: i == _hari
                                  ? AppColors.putih
                                  : AppColors.slate900,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          const FieldLabel('Rentang waktu'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (int i = 0; i < _jamList.length; i++)
                GestureDetector(
                  onTap: () => setState(() => _jam = i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: i == _jam ? AppColors.merk600 : AppColors.putih,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: i == _jam
                            ? AppColors.merk600
                            : AppColors.slate200,
                      ),
                    ),
                    child: Text(
                      _jamList[i],
                      style: T.label.copyWith(
                        color: i == _jam ? AppColors.putih : AppColors.slate600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          const FieldLabel('Catatan untuk pengepul (opsional)'),
          const SizedBox(height: 8),
          AppTextField(
            hint: 'Contoh: barang di garasi, bel rusak',
            controller: _catatan,
          ),
          const SizedBox(height: 16),
          InkWell(
            onTap: _pickingPhoto ? null : _pilihFotoBarang,
            borderRadius: BorderRadius.circular(16),
            child: CustomPaint(
              painter: DashedBorderPainter(),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    if (_photoImage == null)
                      const IconBox(
                        LucideIcons.upload,
                        size: 40,
                        iconSize: 18,
                        bg: AppColors.slate50,
                        fg: AppColors.slate600,
                        radius: 12,
                      )
                    else
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.file(
                          _photoImage!,
                          width: 64,
                          height: 64,
                          fit: BoxFit.cover,
                        ),
                      ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _photoImage == null
                                ? 'Foto barang (opsional)'
                                : 'Foto siap diunggah',
                            style: T.bodyBold,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _pickingPhoto
                                ? 'Memilih foto...'
                                : _photoImage == null
                                ? 'JPG/PNG/WebP maks. 5 MB; bantu pengepul menyiapkan armada'
                                : 'Ketuk untuk mengganti foto',
                            style: T.s,
                          ),
                        ],
                      ),
                    ),
                    if (_photoImage != null)
                      IconButton(
                        tooltip: 'Hapus foto',
                        onPressed: () => setState(() => _photoImage = null),
                        icon: const Icon(LucideIcons.x),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomActions(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${_collector?.name ?? 'Pengepul'} · ${estimatedWeight.toStringAsFixed(1)} kg',
                  style: T.s,
                ),
                Text(
                  '± ${rupiah(estimatedTotal)}',
                  style: T.bodyBold.copyWith(color: AppColors.nilai700),
                ),
              ],
            ),
            const SizedBox(height: 10),
            PrimaryButton(
              label: 'Kirim Permintaan',
              onTap: _loading
                  ? () => toast(context, 'Alamat masih dimuat')
                  : _kirimPermintaan,
            ),
          ],
        ),
      ),
    );
  }
}

/// Border putus-putus radius 16 (kotak unggah foto).
class DashedBorderPainter extends CustomPainter {
  final Color color;
  final double radius;
  DashedBorderPainter({this.color = AppColors.slate300, this.radius = 16});

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    canvas.drawRRect(rrect, Paint()..color = AppColors.putih);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (final metric in (Path()..addRRect(rrect)).computeMetrics()) {
      double d = 0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 5), paint);
        d += 9;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
