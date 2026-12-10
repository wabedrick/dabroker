/// Conditional listing details shared by the wizard's display, validation and payload.
class ListingField {
  const ListingField(
    this.key,
    this.label, {
    this.required = true,
    this.options = const [],
    this.numeric = false,
    this.integer = false,
    this.min = 0,
    this.max = 1000000000000,
    this.maxLength = 150,
    this.date = false,
  });
  final String key, label;
  final bool required, numeric, integer, date;
  final List<String> options;
  final double min, max;
  final int maxLength;

  String? validate(String? raw) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty) return required ? '$label is required' : null;
    if (options.isNotEmpty && !options.contains(value)) return 'Choose $label';
    if (numeric) {
      final number = double.tryParse(value);
      if (number == null ||
          !number.isFinite ||
          number < min ||
          number > max ||
          (integer && int.tryParse(value) == null)) {
        return 'Enter ${integer ? 'a whole number' : 'a number'} between $min and $max';
      }
    } else if (date) {
      final parsed = DateTime.tryParse(value);
      if (parsed == null ||
          parsed.toIso8601String().substring(0, 10) != value) {
        return 'Use YYYY-MM-DD';
      }
    } else if (value.length > maxLength) {
      return 'Use at most $maxLength characters';
    }
    return null;
  }

  dynamic parse(String value) => numeric
      ? (integer ? int.parse(value.trim()) : double.parse(value.trim()))
      : value.trim();
}

class PropertyListingForm {
  static const types = [
    'house',
    'apartment',
    'land',
    'commercial',
    'office',
    'studio',
    'warehouse',
    'rental',
    'hostel',
    'bank_property',
  ];
  static const assetTypes = [
    'house',
    'apartment',
    'land',
    'commercial',
    'office',
    'studio',
    'warehouse',
    'hostel',
  ];
  static const managedKeys = [
    'bedrooms',
    'bathrooms',
    'floor_number',
    'building_name',
    'land_use',
    'tenure',
    'title_status',
    'rent_period',
    'min_lease_months',
    'security_deposit',
    'commercial_use',
    'office_layout',
    'ceiling_height',
    'loading_access',
    'guest_capacity',
    'asset_type',
    'bank_name',
    'bank_reference',
    'sale_method',
    'auction_date',
  ];

  static String label(String value) => value
      .split('_')
      .map(
        (word) =>
            word.isEmpty ? '' : '${word[0].toUpperCase()}${word.substring(1)}',
      )
      .join(' ');

  static String assetType(String type, Map<String, dynamic> values) =>
      type == 'bank_property'
      ? (values['asset_type'] as String? ?? 'house')
      : type;

  static List<ListingField> fields(
    String type,
    String category,
    Map<String, dynamic> values,
  ) {
    final asset = assetType(type, values);
    final fields = <ListingField>[
      if (type == 'bank_property') ...[
        const ListingField(
          'asset_type',
          'Underlying property type',
          options: assetTypes,
        ),
        const ListingField('bank_name', 'Bank name'),
        const ListingField(
          'bank_reference',
          'Listing / asset reference',
          maxLength: 100,
        ),
        const ListingField(
          'sale_method',
          'Sale method',
          options: ['direct_sale', 'auction'],
        ),
        if (values['sale_method'] == 'auction')
          const ListingField('auction_date', 'Auction date', date: true),
      ],
      if (['house', 'apartment', 'rental'].contains(asset))
        ListingField(
          'bedrooms',
          'Bedrooms',
          numeric: true,
          integer: true,
          min: asset == 'house' ? 1 : 0,
          max: 1000,
        ),
      if (asset != 'land')
        ListingField(
          'bathrooms',
          'Bathrooms',
          numeric: true,
          integer: true,
          required: !['commercial', 'office', 'warehouse'].contains(asset),
          min: ['commercial', 'office', 'warehouse'].contains(asset) ? 0 : 1,
          max: 1000,
        ),
      if (['apartment', 'studio'].contains(asset)) ...[
        const ListingField(
          'floor_number',
          'Floor number (0 = ground)',
          numeric: true,
          integer: true,
          max: 200,
        ),
        const ListingField('building_name', 'Building name', required: false),
      ],
      if (asset == 'land')
        const ListingField(
          'land_use',
          'Land use',
          options: [
            'residential',
            'commercial',
            'agricultural',
            'industrial',
            'mixed_use',
            'other',
          ],
        ),
      if (asset == 'commercial')
        const ListingField(
          'commercial_use',
          'Commercial use',
          options: [
            'retail',
            'office',
            'mixed',
            'industrial',
            'hospitality',
            'other',
          ],
        ),
      if (asset == 'office')
        const ListingField(
          'office_layout',
          'Office layout',
          options: ['open_plan', 'partitioned', 'shared'],
        ),
      if (asset == 'warehouse') ...[
        const ListingField(
          'ceiling_height',
          'Ceiling height (metres)',
          numeric: true,
          min: 0.000001,
          max: 100,
        ),
        const ListingField(
          'loading_access',
          'Loading access',
          options: ['truck', 'light_vehicle', 'none'],
        ),
      ],
      if (asset == 'hostel')
        const ListingField(
          'guest_capacity',
          'Guest capacity',
          numeric: true,
          integer: true,
          min: 1,
          max: 10000,
        ),
      if (category == 'rent') ...[
        const ListingField(
          'rent_period',
          'Rent payment period',
          options: ['weekly', 'monthly', 'yearly'],
        ),
        const ListingField(
          'min_lease_months',
          'Minimum lease (months)',
          numeric: true,
          integer: true,
          min: 1,
          max: 1200,
        ),
        const ListingField(
          'security_deposit',
          'Security deposit (listing currency)',
          required: false,
          numeric: true,
        ),
      ] else ...[
        const ListingField(
          'tenure',
          'Land tenure',
          options: [
            'freehold',
            'leasehold',
            'mailo',
            'customary',
            'other',
            'unknown',
          ],
        ),
        const ListingField(
          'title_status',
          'Title document status',
          options: ['available', 'pending', 'not_available', 'unknown'],
        ),
      ],
    ];
    return fields;
  }

  static Map<String, dynamic> metadata(
    String type,
    String category,
    Map<String, dynamic> existing,
    Map<String, String> input,
  ) {
    final result = Map<String, dynamic>.from(existing)
      ..removeWhere((key, _) => managedKeys.contains(key));
    for (final field in fields(type, category, input)) {
      final value = input[field.key]?.trim() ?? '';
      if (value.isNotEmpty) {
        result[field.key] = field.parse(value);
      } else if (!field.required) {
        result[field.key] = null;
      }
    }
    result['listing_form_version'] = 2;
    return result;
  }
}
