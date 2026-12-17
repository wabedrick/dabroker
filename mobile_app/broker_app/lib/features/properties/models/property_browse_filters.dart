import 'property_amenities.dart';
import 'property_query_params.dart';

/// How property browsing filters change and how they read. Pure so the rules
/// can be unit tested; the home screen and filter sheet only forward taps.
extension PropertyBrowseFilters on PropertyQueryParams {
  /// Property types offered in the filter sheet; '' means any type.
  static const types = <String, String>{
    '': 'All types',
    'house': 'House',
    'apartment': 'Apartment',
    'land': 'Land',
    'commercial': 'Commercial',
    'office': 'Office',
    'studio': 'Studio',
    'warehouse': 'Warehouse',
    'hostel': 'Hostel',
    'rental': 'Rental',
    'bank_property': 'Bank-owned',
  };

  bool get hasPlace => search != null || latitude != null;

  /// Filters chosen in the sheet, which the search bar marks as active.
  bool get hasFilters =>
      type != null ||
      priceMin != null ||
      priceMax != null ||
      amenities?.isNotEmpty == true ||
      sort != null;

  bool get showsRent => category == 'rent' && type != 'land';
  bool get showsSale => category == 'sale' && type != 'land';
  bool get showsLand => type == 'land';

  /// What the search bar says is being searched for.
  String title(String placeLabel) =>
      search ??
      (latitude != null
          ? (placeLabel.isEmpty ? 'Nearby properties' : placeLabel)
          : 'Where are you looking?');

  String get summary {
    final market = switch (category) {
      'rent' => 'Rent · Monthly prices',
      'sale' => 'Buy a property',
      _ => 'Buy or rent',
    };
    return '${type == 'land' ? 'Land · ' : ''}$market · ${currency ?? 'UGX'}';
  }

  /// The form the list provider receives: everything but land defaults to
  /// rentals, and amenities that do not apply to the type are dropped.
  PropertyQueryParams normalized() => copyWith(
    category: type == 'land' ? category : (category ?? 'rent'),
    amenities: amenities == null
        ? null
        : PropertyAmenities.clean(type, amenities!),
  );

  /// Drops the place searched for; "nearest" means nothing without one.
  PropertyQueryParams withoutPlace() => copyWith(
    search: null,
    latitude: null,
    longitude: null,
    radiusKm: null,
    sort: sort == 'nearest' ? null : sort,
  );

  /// Searches within 50 km of the device, nearest first.
  PropertyQueryParams near(double latitude, double longitude) => copyWith(
    search: null,
    latitude: latitude,
    longitude: longitude,
    radiusKm: 50,
    sort: 'nearest',
  );

  /// Applies a search sheet choice: a map point searches nearby, text
  /// searches by name. Bank-owned listings are only for sale.
  PropertyQueryParams searched({
    required String query,
    required double? latitude,
    required double? longitude,
    required String? category,
  }) => copyWith(
    search: latitude != null || query.isEmpty ? null : query,
    latitude: latitude,
    longitude: longitude,
    radiusKm: latitude == null ? null : 50,
    sort: latitude != null
        ? 'nearest'
        : sort == 'nearest'
        ? null
        : sort,
    category: category,
    type: category == 'rent' && type == 'bank_property' ? null : type,
  );

  PropertyQueryParams forRent() => copyWith(
    category: 'rent',
    type: type == 'bank_property' || type == 'land' ? null : type,
  );

  PropertyQueryParams forSale() =>
      copyWith(category: 'sale', type: type == 'land' ? null : type);

  PropertyQueryParams landOnly() => copyWith(type: 'land', category: null);

  /// Changes the type in the filter sheet. Bank-owned listings are only for
  /// sale, and amenities that do not apply to the new type are dropped.
  PropertyQueryParams withType(String key) => copyWith(
    type: key.isEmpty ? null : key,
    category: key == 'bank_property' ? 'sale' : category,
    amenities: PropertyAmenities.clean(key, amenities ?? []),
  );

  PropertyQueryParams toggleAmenity(String amenity) {
    final next = [...?amenities];
    if (!next.remove(amenity)) next.add(amenity);
    return copyWith(amenities: next.isEmpty ? null : next);
  }

  /// "Clear Filters" in the sheet keeps the place and market.
  PropertyQueryParams withoutFilters() => copyWith(
    type: null,
    sort: null,
    amenities: null,
    priceMin: null,
    priceMax: null,
    currency: 'UGX',
  );
}
