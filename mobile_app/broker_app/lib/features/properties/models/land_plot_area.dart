class LandPlotArea {
  static const minimumSquareMetres = 450.0;
  static const squareMetresPerUnit = <String, double>{
    'sqm': 1,
    'sqft': 0.09290304,
    'acres': 4046.8564224,
    'hectares': 10000,
  };

  static bool applies(String country, String asset) =>
      asset == 'land' &&
      const [
        'uganda',
        'ug',
        'uga',
        'republic of uganda',
      ].contains(country.trim().toLowerCase());

  static double? minimum(String unit) {
    final factor = squareMetresPerUnit[unit];
    return factor == null
        ? null
        : (minimumSquareMetres / factor * 100000000).ceil() / 100000000;
  }

  static String minimumLabel(String unit) =>
      (minimum(unit) ?? minimumSquareMetres)
          .toStringAsFixed(8)
          .replaceFirst(RegExp(r'0+$'), '')
          .replaceFirst(RegExp(r'\.$'), '');

  static String guidance(String unit) =>
      'Uganda land: minimum 450 m² (approximately 50 × 100 ft). Enter at least ${minimumLabel(unit)} $unit.';

  static String? validate(
    String? raw, {
    required String country,
    required String asset,
    required String unit,
  }) {
    if (raw == null || raw.trim().isEmpty) {
      return asset == 'land' ? 'Plot area is required for land' : null;
    }
    final value = double.tryParse(raw.trim());
    if (value == null || !value.isFinite || value <= 0) {
      return 'Enter a positive size';
    }
    final limit = minimum(unit);
    if (applies(country, asset) && limit != null && value < limit) {
      return 'Minimum ${minimumLabel(unit)} $unit for Uganda land (450 m²)';
    }
    return null;
  }
}
