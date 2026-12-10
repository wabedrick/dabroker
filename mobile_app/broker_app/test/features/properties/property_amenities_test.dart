import 'package:broker_app/features/properties/models/property_amenities.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('land uses land amenities for rent, sale and search', () {
    for (final options in [
      PropertyAmenities.listing('land', 'rent'),
      PropertyAmenities.listing('land', 'sale'),
      PropertyAmenities.search('land'),
    ]) {
      expect(
        options,
        containsAll([
          'Road Access',
          'Water Available',
          'Electricity Available',
          'Fenced',
        ]),
      );
      expect(options, isNot(contains('Self-Contained')));
      expect(options, isNot(contains('Separate Yaka Meter')));
    }
  });
  test(
    'land drops saved housing selections and preserves custom land features',
    () {
      expect(
        PropertyAmenities.clean('land', [
          'Self-Contained',
          'Separate Yaka Meter',
          'Elevator Available',
          'Road Access',
          'Borehole',
        ]),
        ['Road Access', 'Borehole'],
      );
      expect(PropertyAmenities.clean('house', ['Self-Contained']), [
        'Self-Contained',
      ]);
    },
  );
  test('residential amenities remain available for apartment rentals', () {
    expect(
      PropertyAmenities.listing('apartment', 'rent'),
      containsAll([
        'Self-Contained',
        'Separate Yaka Meter',
        'Elevator Available',
      ]),
    );
    expect(PropertyAmenities.search(null), contains('Self-Contained'));
  });
}
