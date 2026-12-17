import 'package:broker_app/features/properties/models/property_browse_filters.dart';
import 'package:broker_app/features/properties/models/property_query_params.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const base = PropertyQueryParams();

  test('a place search and dropping it', () {
    final nearby = base.copyWith(sort: 'price_asc').near(0.3, 32.6);
    expect(
      (nearby.latitude, nearby.radiusKm, nearby.sort, nearby.search),
      (0.3, 50.0, 'nearest', null),
    );
    expect(nearby.hasPlace, isTrue);
    expect(nearby.title(''), 'Nearby properties');
    expect(nearby.title('Kampala'), 'Kampala');

    final cleared = nearby.withoutPlace();
    expect(
      (cleared.latitude, cleared.radiusKm, cleared.sort),
      (null, null, null),
    );
    expect(cleared.hasPlace, isFalse);
    expect(cleared.title(''), 'Where are you looking?');
    // A chosen sort survives clearing the place.
    expect(
      base.copyWith(search: 'Ntinda', sort: 'price_desc').withoutPlace().sort,
      'price_desc',
    );
  });

  test('search sheet choices', () {
    final text = base
        .copyWith(sort: 'nearest', type: 'bank_property')
        .searched(
          query: 'Ntinda',
          latitude: null,
          longitude: null,
          category: 'rent',
        );
    expect(
      (text.search, text.sort, text.type, text.category),
      ('Ntinda', null, null, 'rent'),
    );
    final point = base.searched(
      query: 'Gulu',
      latitude: 2.7,
      longitude: 32.3,
      category: 'sale',
    );
    expect((point.search, point.radiusKm, point.sort), (null, 50.0, 'nearest'));
  });

  test('market chips', () {
    final land = base.copyWith(category: 'rent').landOnly();
    expect(
      (land.type, land.category, land.showsLand, land.showsRent),
      ('land', null, true, false),
    );
    expect(land.forRent().type, isNull);
    expect(base.copyWith(type: 'bank_property').forRent().type, isNull);
    expect(
      base.copyWith(type: 'bank_property').forSale().type,
      'bank_property',
    );
    expect(land.forSale().showsSale, isTrue);
  });

  test('normalizing defaults to rentals except for land', () {
    expect(base.normalized().category, 'rent');
    expect(base.landOnly().normalized().category, isNull);
    final cleaned = base
        .copyWith(type: 'land', amenities: ['Swimming Pool', 'Fenced'])
        .normalized();
    expect(cleaned.amenities, ['Fenced']);
  });

  test('filter sheet edits', () {
    var params = base.copyWith(amenities: ['Parking', 'Fenced']);
    params = params.withType('land');
    expect(params.amenities, ['Fenced']);
    expect(base.withType('bank_property').category, 'sale');
    expect(base.withType('').type, isNull);

    params = params.toggleAmenity('Fenced');
    expect(params.amenities, isNull);
    params = params.toggleAmenity('Road Access');
    expect(params.amenities, ['Road Access']);
    expect(params.hasFilters, isTrue);

    final cleared = params
        .copyWith(priceMin: 10, currency: 'USD', search: 'Jinja')
        .withoutFilters();
    expect(cleared.hasFilters, isFalse);
    expect((cleared.currency, cleared.search), ('UGX', 'Jinja'));
  });

  test('summary', () {
    expect(base.summary, 'Buy or rent · UGX');
    expect(base.forRent().summary, 'Rent · Monthly prices · UGX');
    expect(
      base.landOnly().copyWith(category: 'sale', currency: 'USD').summary,
      'Land · Buy a property · USD',
    );
  });
}
