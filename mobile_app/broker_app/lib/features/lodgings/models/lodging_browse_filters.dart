import 'package:intl/intl.dart';

/// The filters the lodging browse header shows. A record so equal filters
/// compare equal and feed-only updates leave the header alone.
typedef LodgingBrowseFilters = ({
  String? typeFilter,
  String? searchQuery,
  double? latitude,
  double? longitude,
  double? radius,
  double? north,
  double? south,
  double? east,
  double? west,
  String? sortBy,
  double? minPrice,
  double? maxPrice,
  String? currency,
  DateTime? checkIn,
  DateTime? checkOut,
  int guests,
});

/// How lodging browse filters read. Pure so the wording can be tested.
extension LodgingBrowseText on LodgingBrowseFilters {
  /// Searching near a point or within a map area.
  bool get hasArea => latitude != null || north != null;

  /// Anything narrowing the list; back clears these before leaving.
  bool get isFiltered =>
      searchQuery != null ||
      latitude != null ||
      longitude != null ||
      typeFilter != null ||
      checkIn != null ||
      minPrice != null ||
      maxPrice != null ||
      guests != 1 ||
      sortBy != null ||
      north != null;

  /// Filters chosen outside the search sheet, which the bar marks active.
  bool get hasFilters =>
      minPrice != null ||
      maxPrice != null ||
      typeFilter != null ||
      sortBy != null;

  /// A place, dates or party size the search bar can clear.
  bool get hasSearch =>
      searchQuery != null || latitude != null || checkIn != null || guests != 1;

  String title(String placeLabel) => searchQuery?.isNotEmpty == true
      ? searchQuery!
      : latitude != null
      ? (placeLabel.isEmpty ? 'Nearby stays' : placeLabel)
      : 'Where would you like to stay?';

  String get datesLabel => checkIn == null || checkOut == null
      ? 'Any dates'
      : '${DateFormat('MMM d').format(checkIn!)}–${DateFormat('MMM d').format(checkOut!)}';

  String get summary =>
      '$datesLabel · $guests ${guests == 1 ? 'guest' : 'guests'}';

  String get areaBanner {
    final label = typeFilter != null
        ? lodgingTypePlural(typeFilter!)
        : 'Lodgings';
    return latitude != null
        ? 'Showing $label near selected location'
        : 'Showing $label in selected area';
  }

  /// "Lodge", "Guest House", ... for empty states.
  String get emptyLabel =>
      typeFilter != null ? lodgingTypeSingular(typeFilter!) : 'Lodging';
}

/// A lodging type key as a plural label: `guest_house` → "Guest Houses".
String lodgingTypePlural(String type) {
  switch (type.toLowerCase()) {
    case 'hotel' || 'hotels':
      return 'Hotels';
    case 'hostel' || 'hostels':
      return 'Hostels';
    case 'resort' || 'resorts':
      return 'Resorts';
    case 'lodge' || 'lodges':
      return 'Lodges';
    case 'apartment' || 'apartments':
      return 'Apartments';
    case 'villa' || 'villas':
      return 'Villas';
    case 'guest_house' || 'guest_houses' || 'guesthouse':
      return 'Guest Houses';
    case 'campsite' || 'campsites':
      return 'Campsites';
    case 'bnb':
      return 'B&Bs';
  }
  final clean = type.replaceAll('_', ' ').toLowerCase();
  if (clean.isEmpty) return type;
  final capitalized = clean
      .split(' ')
      .map(
        (word) =>
            word.isEmpty ? '' : '${word[0].toUpperCase()}${word.substring(1)}',
      )
      .join(' ');
  return capitalized.endsWith('s') ? capitalized : '${capitalized}s';
}

/// A lodging type key as a singular label: `bnb` → "B&B".
String lodgingTypeSingular(String type) {
  final plural = lodgingTypePlural(type);
  if (plural == 'B&Bs') return 'B&B';
  if (plural.endsWith('Houses')) return plural.substring(0, plural.length - 1);
  if (plural.endsWith('s')) return plural.substring(0, plural.length - 1);
  return plural;
}
