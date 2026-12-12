/// Shared parsing for listing amounts; validation decides whether zero is valid.
double? parseListingAmount(String raw, {bool allowSuffix = false}) {
  var value = raw.trim().toUpperCase();
  var multiplier = 1.0;
  if (allowSuffix && value.isNotEmpty) {
    final suffix = value[value.length - 1];
    multiplier =
        const {'K': 1000.0, 'M': 1000000.0, 'B': 1000000000.0}[suffix] ?? 1;
    if (multiplier != 1) value = value.substring(0, value.length - 1).trim();
  }
  if (value.contains(',')) {
    if (!RegExp(r'^[+-]?\d{1,3}(?:,\d{3})+(?:\.\d+)?$').hasMatch(value)) {
      return null;
    }
    value = value.replaceAll(',', '');
  }
  final number = double.tryParse(value);
  if (number == null) return null;
  final amount = number * multiplier;
  return amount.isFinite ? amount : null;
}
