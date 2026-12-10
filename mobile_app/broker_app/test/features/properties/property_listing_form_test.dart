import 'package:broker_app/features/properties/models/property_listing_form.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('land rental has lease terms and land use, without housing fields', () {
    final fields = PropertyListingForm.fields('land', 'rent', {});
    expect(
      fields.map((f) => f.key),
      containsAll([
        'land_use',
        'rent_period',
        'min_lease_months',
        'security_deposit',
      ]),
    );
    expect(fields.map((f) => f.key), isNot(contains('bedrooms')));
    expect(fields.map((f) => f.key), isNot(contains('tenure')));
    expect(
      fields.firstWhere((f) => f.key == 'security_deposit').validate(''),
      isNull,
    );
    expect(
      fields.firstWhere((f) => f.key == 'min_lease_months').validate(''),
      isNotNull,
    );
  });
  test(
    'apartment accepts studio bedrooms and ground floor, house needs bedrooms',
    () {
      final apartment = PropertyListingForm.fields('apartment', 'sale', {});
      expect(
        apartment.firstWhere((f) => f.key == 'floor_number').validate('0'),
        isNull,
      );
      expect(
        apartment.firstWhere((f) => f.key == 'bedrooms').validate('0'),
        isNull,
      );
      expect(
        PropertyListingForm.fields(
          'house',
          'sale',
          {},
        ).firstWhere((f) => f.key == 'bedrooms').validate('0'),
        isNotNull,
      );
    },
  );
  test(
    'bank auction uses underlying asset requirements and requires auction date',
    () {
      final fields = PropertyListingForm.fields('bank_property', 'sale', {
        'asset_type': 'land',
        'sale_method': 'auction',
      });
      expect(
        fields.map((f) => f.key),
        containsAll([
          'bank_name',
          'bank_reference',
          'auction_date',
          'land_use',
        ]),
      );
      expect(fields.map((f) => f.key), isNot(contains('bathrooms')));
      final date = fields.firstWhere((f) => f.key == 'auction_date');
      expect(date.validate('2027-02-30'), isNotNull);
      expect(date.validate('2027-02-20'), isNull);
    },
  );
  test('all asset profiles have distinct requirements', () {
    const expected = {
      'house': 'bedrooms',
      'apartment': 'floor_number',
      'land': 'land_use',
      'commercial': 'commercial_use',
      'office': 'office_layout',
      'studio': 'floor_number',
      'warehouse': 'loading_access',
      'hostel': 'guest_capacity',
      'rental': 'bedrooms',
    };
    for (final entry in expected.entries) {
      expect(
        PropertyListingForm.fields(entry.key, 'rent', {}).map((f) => f.key),
        contains(entry.value),
      );
    }
  });
  test(
    'payload drops hidden details, retains custom metadata and numeric zero',
    () {
      final result = PropertyListingForm.metadata(
        'apartment',
        'sale',
        {
          'whatsapp': '+256700000000',
          'min_lease_months': 6,
          'land_use': 'residential',
        },
        {
          'bedrooms': '0',
          'bathrooms': '1',
          'floor_number': '0',
          'tenure': 'mailo',
          'title_status': 'available',
          'rent_period': 'monthly',
        },
      );
      expect(result.containsKey('building_name'), isTrue);
      expect(result['building_name'], isNull);
      expect(result['floor_number'], 0);
      expect(result['bedrooms'], 0);
      expect(result['listing_form_version'], 2);
      expect(result['whatsapp'], '+256700000000');
      expect(result, isNot(contains('min_lease_months')));
      expect(result, isNot(contains('land_use')));
      expect(result, isNot(contains('rent_period')));
    },
  );
  test(
    'numeric validators reject negative, fractional counts and nonfinite values',
    () {
      final fields = PropertyListingForm.fields('hostel', 'rent', {});
      final capacity = fields.firstWhere((f) => f.key == 'guest_capacity');
      for (final value in ['0', '-1', '1.5', 'NaN', 'Infinity', '10001']) {
        expect(capacity.validate(value), isNotNull);
      }
    },
  );
}
