/// Amenity choices and cleanup for vacant land, including bank-owned land.
class PropertyAmenities {
  static const land = [
    'Road Access',
    'Water Available',
    'Electricity Available',
    'Fenced',
  ];
  static const apartment = [
    '24/7 Security',
    'Serviced',
    'Generator Backup',
    'Elevator Available',
  ];
  static const rental = [
    'Self-Contained',
    'Separate Yaka Meter',
    'Shared Outside Toilet',
    'Gated Compound',
  ];
  static const _housingOnly = [
    ...rental,
    'Serviced',
    'Generator Backup',
    'Elevator Available',
    'Parking',
    'Swimming Pool',
  ];

  static List<String> listing(String asset, String category) {
    if (asset == 'land') return land;
    return [
      if (asset == 'apartment') ...apartment,
      if (category == 'rent') ...rental,
    ];
  }

  static List<String> search(String? type) =>
      type == 'land' ? land : [...apartment, ...rental];

  // Keep custom amenities on existing listings; discard known housing choices
  // when changing to land rather than silently submitting hidden selections.
  static List<String> clean(String? asset, Iterable<String> selected) =>
      selected
          .where((value) => asset != 'land' || !_housingOnly.contains(value))
          .toList();
}
