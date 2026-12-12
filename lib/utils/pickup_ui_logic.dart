import '../models/transaksi_model.dart';

const kAmbangSelisihBerat = 0.10;

int? pickupTrackerStep(String status) => switch (status) {
  'menunggu' => 1,
  'dijadwalkan' => 2,
  'dijemput' => 3,
  'ditimbang' => 4,
  'selesai' => 5,
  _ => null,
};

bool requestMatchesCollectorTab(int tab, String status) => switch (tab) {
  0 => status == 'menunggu',
  1 => status == 'dijadwalkan',
  2 => status == 'dijemput' || status == 'ditimbang',
  3 => status == 'selesai' || status == 'dibatalkan',
  _ => false,
};

bool openRequestMatchesFilter(
  TransaksiModel request,
  String filter, {
  required String collectorDistrict,
  required Map<int, String> materialCategories,
}) {
  if (filter == 'Semua') return true;
  if (filter == 'Kecamatan saya') {
    final requestDistrict = request.address['kecamatan']?.toString().trim();
    return collectorDistrict.trim().isNotEmpty &&
        requestDistrict?.toLowerCase() ==
            collectorDistrict.trim().toLowerCase();
  }
  if (filter != 'Logam' && filter != 'Elektronik') return false;
  return request.items.any((item) {
    final materialId = int.tryParse(item['material_id']?.toString() ?? '');
    return materialCategories[materialId] == filter;
  });
}

class PickupWeightDifference {
  final double percentage;
  final bool aboveEstimate;

  const PickupWeightDifference({
    required this.percentage,
    required this.aboveEstimate,
  });
}

PickupWeightDifference? pickupWeightDifference({
  required double estimatedKg,
  required double actualKg,
}) {
  if (!estimatedKg.isFinite ||
      estimatedKg <= 0 ||
      !actualKg.isFinite ||
      actualKg < 0) {
    return null;
  }
  final difference = (actualKg - estimatedKg) / estimatedKg;
  if (difference.abs() <= kAmbangSelisihBerat) return null;
  return PickupWeightDifference(
    percentage: difference.abs() * 100,
    aboveEstimate: difference > 0,
  );
}
