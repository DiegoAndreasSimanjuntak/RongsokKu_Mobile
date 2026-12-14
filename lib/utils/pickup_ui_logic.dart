import '../models/transaksi_model.dart';

const kAmbangSelisihBerat = 0.10;

class PickupDateOption {
  final DateTime date;
  final String weekdayLabel;
  final String? monthLabel;

  const PickupDateOption({
    required this.date,
    required this.weekdayLabel,
    required this.monthLabel,
  });
}

List<PickupDateOption> buildPickupDateOptions({
  required DateTime now,
  DateTime? selectedDate,
}) {
  DateTime dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  final today = dateOnly(now);
  final dates = List<DateTime>.generate(
    14,
    (index) => today.add(Duration(days: index)),
  );
  final selected = selectedDate == null ? null : dateOnly(selectedDate);
  if (selected != null &&
      (selected.isBefore(today) || selected.isAfter(dates.last))) {
    dates.insert(0, selected);
  }

  const weekdays = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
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

  return [
    for (var index = 0; index < dates.length; index++)
      PickupDateOption(
        date: dates[index],
        weekdayLabel: weekdays[dates[index].weekday - 1],
        monthLabel:
            index == 0 ||
                dates[index].month != dates[index - 1].month ||
                dates[index].year != dates[index - 1].year
            ? months[dates[index].month - 1]
            : null,
      ),
  ];
}

String formatPickupDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

String pickupDateLabel(DateTime date) {
  const weekdays = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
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
  return '${weekdays[date.weekday - 1]}, ${date.day} ${months[date.month - 1]}';
}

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
