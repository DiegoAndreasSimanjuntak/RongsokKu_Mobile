int readInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

bool readBool(dynamic value) {
  if (value is bool) return value;
  return value == 1 || value == '1' || value == 'true';
}

double readDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

List<String> readStringList(dynamic value) {
  if (value is List) return value.map((item) => item.toString()).toList();
  return const [];
}
