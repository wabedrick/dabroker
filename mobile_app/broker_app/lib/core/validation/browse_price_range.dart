final _amountPattern = RegExp(
  r'^(?:(?:\d+|\d{1,3}(?:,\d{3})+)(?:\.\d*)?|\.\d+)$',
);

typedef BrowsePriceRange = ({double? minimum, double? maximum, String? error});

BrowsePriceRange parseBrowsePriceRange(String minimum, String maximum) {
  final lower = minimum.trim();
  final upper = maximum.trim();
  double? amount(String text) {
    if (!_amountPattern.hasMatch(text)) return null;
    final value = double.tryParse(text.replaceAll(',', ''));
    return value != null && value.isFinite && value >= 0 ? value : null;
  }

  final min = amount(lower), max = amount(upper);
  if ((lower.isNotEmpty && min == null) || (upper.isNotEmpty && max == null)) {
    return (
      minimum: null,
      maximum: null,
      error: 'Enter valid, non-negative prices, such as 150000 or 150,000.',
    );
  }
  if (min != null && max != null && max < min) {
    return (
      minimum: min,
      maximum: max,
      error: 'Maximum price must be at least the minimum price.',
    );
  }
  return (minimum: min, maximum: max, error: null);
}
