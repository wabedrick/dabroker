import 'package:broker_app/core/maps/map_support.dart';
import 'package:broker_app/core/validation/listing_amount.dart';
import 'package:broker_app/data/models/lodging.dart';

/// A snapshot of the add/edit lodging wizard: what the host has entered,
/// which step still needs attention, and the request body it becomes.
class LodgingListingDraft {
  const LodgingListingDraft({
    this.type = 'hotel',
    this.currency = 'UGX',
    this.title = '',
    this.price = '',
    this.description = '',
    this.address = '',
    this.city = '',
    this.country = '',
    this.latitude = '',
    this.longitude = '',
    this.maxGuests = '',
    this.totalRooms = '1',
    this.checkInTime = '14:00',
  });

  /// The values to start editing [lodging] from, or an empty draft.
  ///
  /// Apartments and hostels are listed under Properties, so an old lodging
  /// of those types starts with no type and must be given a lodging type.
  factory LodgingListingDraft.from(Lodging? lodging) {
    if (lodging == null) return const LodgingListingDraft();
    final type = lodging.type;
    return LodgingListingDraft(
      type: _propertyTypes.contains(type)
          ? ''
          : type == 'guesthouse'
          ? 'guest_house'
          : type ?? 'hotel',
      currency: lodging.currency ?? 'UGX',
      title: lodging.title,
      price: lodging.pricePerNight?.toString() ?? '',
      description: lodging.description ?? '',
      address: lodging.address ?? '',
      city: lodging.city ?? '',
      country: lodging.country ?? '',
      latitude: lodging.latitude?.toString() ?? '',
      longitude: lodging.longitude?.toString() ?? '',
      maxGuests: lodging.maxGuests?.toString() ?? '',
      totalRooms: lodging.totalRooms?.toString() ?? '1',
      checkInTime: lodging.checkInTime ?? '14:00',
    );
  }

  static const _propertyTypes = [
    'hostel',
    'hostels',
    'apartment',
    'apartments',
    'furnished_apartment',
    'furnished-apartment',
  ];

  static const types = {
    'hotel': 'Hotel',
    'guest_house': 'Guest House',
    'lodge': 'Lodge',
    'resort': 'Resort',
    'villa': 'Villa',
    'cabin': 'Cabin',
    'campsite': 'Campsite',
    'bnb': 'Bed & Breakfast',
  };

  final String type, currency;
  final String title, price, description;
  final String address, city, country, latitude, longitude;
  final String maxGuests, totalRooms;

  /// Local time as `HH:mm`.
  final String checkInTime;

  static String? requiredError(String? value) =>
      value == null || value.trim().isEmpty ? 'Required' : null;

  static String? countError(String? value) =>
      (int.tryParse(value?.trim() ?? '') ?? 0) < 1
      ? 'Enter a whole number of at least 1'
      : null;

  static String? priceError(String? value) {
    final amount = parseListingAmount(value ?? '');
    return amount == null || amount < 0
        ? 'Enter a valid nightly rate of 0 or more'
        : null;
  }

  static String? typeError(String? value) => value == null || value.isEmpty
      ? 'Select a lodging type; apartments and hostels belong under Properties'
      : null;

  /// The first step (0-based) holding a value that cannot be saved, or null.
  int? invalidStep() {
    if (!types.containsKey(type)) return 0;
    if (requiredError(country) != null ||
        requiredError(city) != null ||
        mapCoordinateError(latitude, longitude, latitude: true) != null ||
        mapCoordinateError(longitude, latitude, latitude: false) != null) {
      return 1;
    }
    if (countError(totalRooms) != null ||
        countError(maxGuests) != null ||
        requiredError(description) != null) {
      return 2;
    }
    if (requiredError(title) != null ||
        title.trim().length > 255 ||
        priceError(price) != null) {
      return 4;
    }
    return null;
  }

  /// The create or update body. Amenities are edited elsewhere, so an
  /// update sends back [amenities] unchanged.
  Map<String, dynamic> toPayload({
    List<String> amenities = const [],
    String? organizationId,
  }) => {
    'title': title.trim(),
    'type': type,
    'currency': currency,
    'price_per_night': parseListingAmount(price),
    'max_guests': int.tryParse(maxGuests),
    'total_rooms': int.tryParse(totalRooms),
    'check_in_time': checkInTime,
    'description': description.trim(),
    'address': address.trim(),
    'city': city.trim(),
    'country': country.trim(),
    if (organizationId != null) 'organization': organizationId,
    'latitude': double.tryParse(latitude),
    'longitude': double.tryParse(longitude),
    'amenities': amenities,
  };
}
