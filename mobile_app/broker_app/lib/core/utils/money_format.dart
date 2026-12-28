import 'package:intl/intl.dart';

/// Keep small plots in acres/hectares visible without rounding their area to zero.
String formatArea(num? value) {
  if (value == null || !value.isFinite) return '';
  final formatter = NumberFormat.decimalPattern('en_US')
    ..minimumFractionDigits = 0
    ..maximumFractionDigits = 8;
  return formatter.format(value);
}

/// Consistent formatting for currency/price values across the app.
///
/// Examples:
/// - formatMoney(12500, 'USD') -> "USD 12,500"
/// - formatMoney(12500.5, 'NGN', fractionDigits: 2) -> "NGN 12,500.50"
///
/// For non-currency numeric values (e.g. sizes), use [formatNumber].
String formatMoney(
  num? amount,
  String? currencyCode, {
  int fractionDigits = 0,
  bool compact = true,
}) {
  if (amount == null) return '';

  final code = (currencyCode ?? '').trim().isEmpty
      ? ''
      : currencyCode!.trim().toUpperCase();

  final formatter =
      (compact ? NumberFormat.compact() : NumberFormat.decimalPattern())
        ..minimumFractionDigits = fractionDigits
        ..maximumFractionDigits = fractionDigits;

  final formatted = formatter.format(amount);
  return code.isEmpty ? formatted : '$code $formatted';
}

/// A listing's exact price, such as "UGX 250,000 / night".
String listingPrice(num? amount, String? currencyCode, {String? per}) {
  if (amount == null) return 'Price on request';
  final price = formatMoney(
    amount,
    currencyCode,
    fractionDigits: amount.remainder(1) == 0 ? 0 : 2,
    compact: false,
  );
  return per == null ? price : '$price / $per';
}

/// Formats a plain numeric value with grouping separators.
///
/// Example: formatNumber(12000) -> "12,000"
String formatNumber(num? value, {int fractionDigits = 0}) {
  if (value == null) return '';
  final formatter = NumberFormat.decimalPattern()
    ..minimumFractionDigits = fractionDigits
    ..maximumFractionDigits = fractionDigits;
  return formatter.format(value);
}
