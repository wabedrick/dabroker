/// An exact amount in the currency's smallest unit; never uses floating point.
class MarketplaceMoney {
  const MarketplaceMoney({
    required this.minorUnits,
    required this.currency,
    this.decimals,
  });

  final BigInt minorUnits;
  final String currency;
  final int? decimals;

  String get formatted {
    final precision = decimals;
    if (precision == null) return '$currency $minorUnits minor units';
    if (precision < 0 || precision > 9) {
      throw const FormatException('Invalid currency precision');
    }
    final sign = minorUnits.isNegative ? '-' : '';
    final digits = minorUnits.abs().toString().padLeft(precision + 1, '0');
    final amount = precision == 0
        ? digits
        : '${digits.substring(0, digits.length - precision)}.${digits.substring(digits.length - precision)}';
    return '$currency $sign$amount';
  }
}
