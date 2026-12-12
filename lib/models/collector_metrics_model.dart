class CollectorMetricsModel {
  final double? punctualityRate;
  final double? acceptanceRate;
  final double? priceComplianceRate;

  const CollectorMetricsModel({
    required this.punctualityRate,
    required this.acceptanceRate,
    required this.priceComplianceRate,
  });

  factory CollectorMetricsModel.fromMap(Map<String, dynamic> map) =>
      CollectorMetricsModel(
        punctualityRate: _readPercent(map['punctuality_rate']),
        acceptanceRate: _readPercent(map['acceptance_rate']),
        priceComplianceRate: _readPercent(map['price_compliance_rate']),
      );
}

double? _readPercent(dynamic value) {
  if (value == null) return null;
  final percent = double.tryParse(value.toString());
  if (percent == null || !percent.isFinite) return null;
  return percent;
}
