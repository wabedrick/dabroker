import 'package:broker_app/core/maps/map_support.dart';
import 'package:broker_app/core/validation/listing_amount.dart';
import 'package:broker_app/data/models/property.dart';

import 'land_plot_area.dart';
import 'property_amenities.dart';
import 'property_listing_form.dart';

/// A snapshot of the add/edit property wizard: what the owner has entered,
/// which step still needs attention, and the request body it becomes.
/// Text values are as typed; parsing happens here.
class PropertyListingDraft {
  const PropertyListingDraft({
    this.type = 'house',
    this.category = 'sale',
    this.currency = 'UGX',
    this.sizeUnit = 'sqft',
    this.title = '',
    this.price = '',
    this.description = '',
    this.address = '',
    this.city = '',
    this.country = '',
    this.latitude = '',
    this.longitude = '',
    this.size = '',
    this.houseAge = '',
    this.availableFrom,
    this.amenities = const [],
    this.details = const {},
  });

  /// The values to start editing [property] from, or an empty draft.
  factory PropertyListingDraft.from(Property? property) {
    if (property == null) return const PropertyListingDraft();
    final type = property.type ?? 'house';
    final rentPeriod = property.metadata?['rent_period'];
    return PropertyListingDraft(
      type: type,
      category: categoryFor(type, property.category ?? 'sale'),
      currency: property.currency ?? 'UGX',
      sizeUnit: property.sizeUnit ?? 'sqft',
      title: property.title,
      // Old weekly or yearly rents are asked for again as a monthly amount
      // rather than relabelled.
      price:
          property.category == 'rent' &&
              ['weekly', 'yearly'].contains(rentPeriod)
          ? ''
          : property.price?.toString() ?? '',
      description: property.description ?? '',
      address: property.address ?? '',
      city: property.city ?? '',
      country: property.country ?? '',
      latitude: property.latitude?.toString() ?? '',
      longitude: property.longitude?.toString() ?? '',
      size: property.size?.toString() ?? '',
      houseAge: property.houseAge?.toString() ?? '',
      availableFrom: property.availableFrom,
      amenities: [...?property.amenities],
      details: {
        for (final key in PropertyListingForm.managedKeys)
          key: property.metadata?[key]?.toString() ?? '',
      },
    );
  }

  final String type, category, currency, sizeUnit;
  final String title, price, description;
  final String address, city, country, latitude, longitude;
  final String size, houseAge;
  final DateTime? availableFrom;
  final List<String> amenities;

  /// Type-specific details, keyed by [PropertyListingForm.managedKeys].
  final Map<String, String> details;

  /// Bank-owned listings are only sold; rentals are only let.
  static String categoryFor(String type, String category) => switch (type) {
    'bank_property' => 'sale',
    'rental' => 'rent',
    _ => category,
  };

  String get asset => PropertyListingForm.assetType(type, details);
  bool get isLand => asset == 'land';
  List<ListingField> get fields =>
      PropertyListingForm.fields(type, category, details);
  List<String> get amenityChoices => PropertyAmenities.listing(asset, category);

  String get priceLabel {
    final kind = category == 'rent'
        ? 'Rent per month'
        : details['sale_method'] == 'auction' && type == 'bank_property'
        ? 'Reserve price'
        : 'Asking price';
    return '$kind ($currency) *';
  }

  static double? parsePrice(String value) =>
      parseListingAmount(value, allowSuffix: true);

  static String? priceError(String? value) =>
      (parsePrice(value ?? '') ?? 0) <= 0
      ? 'Enter a positive amount (e.g. 500K)'
      : null;

  static String? houseAgeError(String? value) {
    if (value == null || value.isEmpty) return null;
    final years = int.tryParse(value);
    return years == null || years < 0 || years > 200
        ? 'Enter 0 to 200 years'
        : null;
  }

  String? sizeError(String? value) => LandPlotArea.validate(
    value,
    country: country,
    asset: asset,
    unit: sizeUnit,
  );

  /// The first step (0-based) holding a value that cannot be saved, or null.
  int? invalidStep() {
    if (type == 'bank_property' &&
        !PropertyListingForm.assetTypes.contains(details['asset_type'])) {
      return 0;
    }
    if (city.trim().isEmpty ||
        country.trim().isEmpty ||
        mapCoordinateError(latitude, longitude, latitude: true) != null ||
        mapCoordinateError(longitude, latitude, latitude: false) != null) {
      return 1;
    }
    final area = double.tryParse(size);
    if (sizeError(size) != null ||
        (isLand && area == null) ||
        (size.trim().isNotEmpty &&
            (area == null || !area.isFinite || area <= 0)) ||
        fields.any((field) => field.validate(details[field.key]) != null) ||
        (!isLand && houseAgeError(houseAge) != null)) {
      return 2;
    }
    if (title.trim().isEmpty || priceError(price) != null) return 4;
    return null;
  }

  /// The create or update body. [existingMetadata] keeps details this form
  /// does not manage; [organizationId] lists a new property for a company.
  Map<String, dynamic> toPayload({
    Map<String, dynamic> existingMetadata = const {},
    String? organizationId,
  }) => {
    'title': title.trim(),
    'type': type,
    'category': category,
    'currency': currency,
    'price': parsePrice(price) ?? 0,
    'description': description.trim(),
    'address': address.trim(),
    'city': city.trim(),
    'country': country.trim(),
    if (organizationId != null) 'organization': organizationId,
    'latitude': double.tryParse(latitude),
    'longitude': double.tryParse(longitude),
    'amenities': PropertyAmenities.clean(asset, amenities),
    'metadata': PropertyListingForm.metadata(
      type,
      category,
      existingMetadata,
      details,
    ),
    'size': double.tryParse(size),
    'size_unit': sizeUnit,
    'house_age': isLand ? null : int.tryParse(houseAge),
    'available_from': category == 'rent'
        ? availableFrom?.toIso8601String()
        : null,
  };

  /// Apartments and rentals are let by the room, so saving one continues to
  /// room setup.
  bool get needsRooms => !isLand && (type == 'apartment' || category == 'rent');
}
