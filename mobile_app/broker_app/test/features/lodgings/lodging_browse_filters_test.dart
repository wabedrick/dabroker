import 'package:broker_app/features/lodgings/models/lodging_browse_filters.dart';
import 'package:flutter_test/flutter_test.dart';

LodgingBrowseFilters filters({
  String? type,
  String? search,
  double? latitude,
  double? north,
  String? sort,
  double? minPrice,
  DateTime? checkIn,
  DateTime? checkOut,
  int guests = 1,
}) => (
  typeFilter: type,
  searchQuery: search,
  latitude: latitude,
  longitude: latitude == null ? null : 32.5,
  radius: null,
  north: north,
  south: null,
  east: null,
  west: null,
  sortBy: sort,
  minPrice: minPrice,
  maxPrice: null,
  currency: 'UGX',
  checkIn: checkIn,
  checkOut: checkOut,
  guests: guests,
);

void main() {
  test('type labels', () {
    expect(lodgingTypePlural('guesthouse'), 'Guest Houses');
    expect(lodgingTypePlural('bnb'), 'B&Bs');
    expect(lodgingTypePlural('tree_house'), 'Tree Houses');
    expect(lodgingTypePlural('glamping'), 'Glampings');
    expect(lodgingTypeSingular('guest_house'), 'Guest House');
    expect(lodgingTypeSingular('bnb'), 'B&B');
    expect(lodgingTypeSingular('lodge'), 'Lodge');
    expect(lodgingTypeSingular('campsite'), 'Campsite');
  });

  test('search bar text', () {
    final empty = filters();
    expect(empty.title(''), 'Where would you like to stay?');
    expect(empty.summary, 'Any dates · 1 guest');
    expect(empty.isFiltered, isFalse);
    expect(empty.hasSearch, isFalse);

    final trip = filters(
      latitude: 0.4,
      checkIn: DateTime(2026, 12, 24),
      checkOut: DateTime(2026, 12, 27),
      guests: 3,
    );
    expect(trip.title(''), 'Nearby stays');
    expect(trip.title('Jinja'), 'Jinja');
    expect(trip.summary, 'Dec 24–Dec 27 · 3 guests');
    expect(trip.hasSearch, isTrue);
    expect(trip.hasFilters, isFalse);
    expect(filters(search: 'Lake').title('Jinja'), 'Lake');
  });

  test('area banner and filter flags', () {
    expect(
      filters(latitude: 0.4, type: 'villa').areaBanner,
      'Showing Villas near selected location',
    );
    expect(filters(north: 1).areaBanner, 'Showing Lodgings in selected area');
    expect(filters(north: 1).hasArea, isTrue);
    expect(filters(north: 1).isFiltered, isTrue);
    expect(filters(minPrice: 10).hasFilters, isTrue);
    expect(filters(type: 'bnb').emptyLabel, 'B&B');
    expect(filters().emptyLabel, 'Lodging');
  });
}
