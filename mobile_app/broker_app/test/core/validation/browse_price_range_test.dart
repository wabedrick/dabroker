import 'package:broker_app/core/validation/browse_price_range.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('empty and one-sided budgets remain optional', () {
    expect(parseBrowsePriceRange(' ', '').error, isNull);
    expect(parseBrowsePriceRange(' ', '').minimum, isNull);
    expect(parseBrowsePriceRange('', '250000').maximum, 250000);
    expect(parseBrowsePriceRange('50000', '').minimum, 50000);
  });
  test('grouped prices and decimal amounts retain their values', () {
    final value = parseBrowsePriceRange(' 150,000.50 ', '200,000.75');
    expect(value.error, isNull);
    expect(value.minimum, 150000.5);
    expect(value.maximum, 200000.75);
    expect(parseBrowsePriceRange('.50', '1.').error, isNull);
  });
  test('zero and equal bounds are valid', () {
    expect(parseBrowsePriceRange('0', '0').error, isNull);
    expect(parseBrowsePriceRange('150000', '150000').error, isNull);
  });
  test('reversed bounds are rejected', () {
    expect(
      parseBrowsePriceRange('150000', '50000').error,
      'Maximum price must be at least the minimum price.',
    );
  });
  for (final value in [
    '-1',
    'NaN',
    'Infinity',
    '1e3',
    '12,,000',
    '1,00',
    'unknown',
    '9' * 400,
  ]) {
    test(
      'invalid or nonfinite price is rejected: ${value.length > 20 ? 'overflow' : value}',
      () {
        expect(parseBrowsePriceRange(value, '').error, isNotNull);
        expect(parseBrowsePriceRange('', value).error, isNotNull);
      },
    );
  }
}
