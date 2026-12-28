import 'package:broker_app/core/utils/money_format.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:intl/intl.dart';

import 'property_amenities.dart';

/// A labelled fact shown in a detail table.
typedef PropertyFact = ({String label, String value});

/// Everything the property detail page shows that is derived from the
/// listing rather than typed by the owner: price and location text, trust
/// badges, fact tables, cleaned amenities and the remaining metadata rows.
///
/// Pure and Flutter-free so the rules can be unit tested.
class PropertyDetailFacts {
  PropertyDetailFacts._(this.property, {required this.isOwner})
    : asset = assetTypeOf(property);

  factory PropertyDetailFacts.of(Property property, {bool isOwner = false}) =>
      PropertyDetailFacts._(property, isOwner: isOwner);

  final Property property;
  final bool isOwner;

  /// The kind of asset: the listing type, or for bank-owned listings the
  /// asset the bank is selling (`land`, `house`, ...).
  final String? asset;

  bool get isRent => property.category == 'rent';

  /// What the lister is for this listing, whatever role they signed up with.
  String? get ownerRole => switch (property.category) {
    'rent' => 'Host',
    'sale' => 'Seller',
    _ => null,
  };
  bool get isLand => asset == 'land';

  static String? assetTypeOf(Property property) {
    if (property.type != 'bank_property') return property.type;
    return property.metadata?['asset_type']?.toString();
  }

  String? get location {
    final city = property.city;
    final state = property.state;
    if ((city?.isEmpty ?? true) && (state?.isEmpty ?? true)) return null;
    if (city != null && state != null) return '$city, $state';
    return city ?? state;
  }

  String get price {
    final amount = property.price;
    if (amount == null) return 'Contact for price';
    final text = formatMoney(
      amount,
      property.currency,
      compact: false,
      fractionDigits: amount.remainder(1) == 0 ? 0 : 2,
    );
    return isRent ? '$text / month' : text;
  }

  String get priceCaption => isRent ? 'Monthly rent' : 'Asking price';

  String get category {
    final kind = property.type == 'bank_property'
        ? 'Bank-owned property'
        : titleCase((property.type ?? 'Property').replaceAll('_', ' '));
    return '${isRent ? 'For rent' : 'For sale'} · $kind';
  }

  List<String> get badges {
    final checks = property.identityChecks;
    return [
      if (checks?.identityVerified == true ||
          property.metadata?['owner_identity_verified'] == true)
        'Verified owner',
      if (checks?.physicallyInspected == true) 'Physically inspected',
      if (checks?.organizationVerified == true) 'Verified organization',
      if (property.verifiedAt != null) 'Ownership evidence reviewed',
    ];
  }

  /// Auctions need an approved listing that is still on the market.
  bool get canScheduleAuction =>
      property.status == 'approved' && property.isAvailable != false;

  late final KeyFacts keyFacts = KeyFacts.of(property, asset);

  /// The "At a glance" table.
  List<PropertyFact> get glance => [
    if (asset != null)
      (
        label: property.type == 'bank_property'
            ? 'Bank-owned asset'
            : 'Property type',
        value: titleCase(asset!.replaceAll('_', ' ')),
      ),
    if (property.size != null)
      (
        label: 'Size',
        value: '${formatArea(property.size)} ${property.sizeUnit ?? ''}'.trim(),
      ),
    if (!isLand && property.houseAge != null)
      (label: 'Building age', value: '${property.houseAge} years'),
    if (isOwner && property.status != null)
      (label: 'Publication status', value: titleCase(property.status!)),
    ...keyFacts.facts,
  ];

  /// The "Pricing & history" table: unit price, latest change, listing date.
  List<PropertyFact> get pricing {
    final history = [...?property.priceHistory]
      ..sort(
        (a, b) => (b.changedAt ?? DateTime(1970)).compareTo(
          a.changedAt ?? DateTime(1970),
        ),
      );
    final latest = history.isEmpty ? null : history.first;
    final amount = property.price;
    final size = property.size;
    return [
      if (amount != null && size != null && size > 0)
        (
          label: isRent
              ? 'Monthly rent per ${property.sizeUnit ?? 'unit'}'
              : 'Price per ${property.sizeUnit ?? 'unit'}',
          value: formatMoney(
            amount / size,
            property.currency,
            compact: false,
            fractionDigits: 2,
          ),
        ),
      if (latest?.newPrice != null && latest?.oldPrice != null)
        (
          label: 'Last price change',
          value:
              '${latest!.newPrice! < latest.oldPrice! ? '−' : '+'}${formatMoney((latest.newPrice! - latest.oldPrice!).abs(), property.currency, compact: false)}',
        ),
      if (property.createdAt != null)
        (
          label: 'Listed on',
          value: DateFormat.yMMMd().format(property.createdAt!),
        ),
    ];
  }

  /// Amenities valid for this asset, title-cased, de-duplicated and sorted.
  List<String> get amenities {
    final normalized = PropertyAmenities.clean(asset, property.amenities ?? [])
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .map(titleCase)
        .toSet()
        .toList();
    normalized.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return normalized;
  }

  /// Metadata rows not already shown as key facts, sorted by label.
  /// Internal, empty and asset-irrelevant keys are dropped.
  List<PropertyFact> get details {
    final raw = property.metadata;
    if (raw == null || raw.isEmpty) return const [];
    final rows = [
      for (final entry in raw.entries)
        if (entry.key.trim().isNotEmpty &&
            !_hidden(entry.key) &&
            _useful(entry.value) &&
            !keyFacts.consumedKeys.contains(normalizeMetadataKey(entry.key)))
          (
            label: formatMetadataKey(entry.key),
            value: formatMetadataValue(entry.value),
          ),
    ];
    rows.sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    return rows;
  }

  bool _hidden(String rawKey) {
    final key = normalizeMetadataKey(rawKey);
    if (key.isEmpty || key.startsWith('_') || key.contains('internal')) {
      return true;
    }
    if (const {
      'owner_identity_verified',
      'promotion_label',
      'asset_type',
      'owner_verified',
      'pivot',
      'deleted_at',
    }.contains(key)) {
      return true;
    }
    return isLand && _buildingKeys.contains(key);
  }

  static const _buildingKeys = {
    'bedrooms',
    'beds',
    'bathrooms',
    'baths',
    'floor',
    'floor_number',
    'furnished',
    'furnishing',
    'parking',
    'parking_spaces',
  };

  static bool _useful(Object? value) {
    if (value == null) return false;
    if (value is String) {
      final trimmed = value.trim();
      return trimmed.isNotEmpty && trimmed.toLowerCase() != 'null';
    }
    if (value is Iterable) return value.isNotEmpty;
    if (value is Map) return value.isNotEmpty;
    return true;
  }
}

/// Up to eight headline facts (beds, baths, parking, ...) found in free-form
/// metadata, plus the normalized keys they came from so the details table
/// does not repeat them.
class KeyFacts {
  const KeyFacts(this.facts, this.consumedKeys);

  final List<PropertyFact> facts;
  final Set<String> consumedKeys;

  static const _landFields = {
    'tenure': 'Tenure',
    'title_status': 'Title status',
    'road_access': 'Road access',
    'land_use': 'Land use',
  };

  factory KeyFacts.of(Property property, String? asset) {
    final metadata = property.metadata ?? const <String, dynamic>{};

    // The first non-empty value whose key equals (or contains) a matcher.
    String? find(List<String> matchers, {bool contains = false}) {
      for (final entry in metadata.entries) {
        final key = normalizeMetadataKey(entry.key);
        for (final matcher in matchers) {
          if (contains ? key.contains(matcher) : key == matcher) {
            final value = formatMetadataValue(entry.value);
            if (value != '-' && value.trim().isNotEmpty) return value;
          }
        }
      }
      return null;
    }

    String? keyOf(List<String> matchers, {bool contains = false}) {
      for (final entry in metadata.entries) {
        final key = normalizeMetadataKey(entry.key);
        for (final matcher in matchers) {
          if (contains ? key.contains(matcher) : key == matcher) return key;
        }
      }
      return null;
    }

    if (asset == 'land') {
      return KeyFacts([
        for (final entry in _landFields.entries)
          if (find([entry.key]) case final value?)
            (label: entry.value, value: titleCase(value.replaceAll('_', ' '))),
      ], _landFields.keys.toSet());
    }

    final facts = <PropertyFact>[];
    final consumed = <String>{};

    // [exact] keys are tried first; [fuzzy] substrings are the fallback.
    void add(String label, List<String> exact, [List<String>? fuzzy]) {
      final value =
          find(exact) ?? (fuzzy == null ? null : find(fuzzy, contains: true));
      final trimmed = value?.trim();
      if (trimmed == null || trimmed.isEmpty || trimmed == '-') return;
      facts.add((label: label, value: trimmed));
      final key =
          keyOf(exact) ??
          (fuzzy == null
              ? null
              : keyOf(_consumedFuzzy[label]!, contains: true));
      if (key != null) consumed.add(key);
    }

    add('Beds', const ['bedrooms', 'beds', 'bed_rooms', 'bedroom_count']);
    add('Baths', const ['bathrooms', 'baths', 'bath_rooms', 'bathroom_count']);
    add('Parking', const [
      'parking',
      'parking_spaces',
      'garage',
      'garage_spaces',
    ]);
    add('Floor', const ['floor', 'floor_number', 'level']);
    add(
      'Furnishing',
      const ['furnished', 'furnishing', 'furnish_status'],
      const ['furnish'],
    );
    add('Pets', const ['pet_friendly', 'pets_allowed', 'pets'], const ['pet']);
    add(
      'Fees',
      const ['hoa_fee', 'association_fee', 'maintenance_fee'],
      const ['hoa', 'fee', 'maintenance'],
    );
    add(
      'Lot',
      const ['lot_size', 'land_size', 'plot_size'],
      const ['lot', 'land', 'plot'],
    );

    // Keep the section compact.
    return KeyFacts(facts.take(8).toList(), consumed);
  }

  /// The substrings used to find which key a fuzzy match consumed. They
  /// differ from the value search for fees, which match any "fee" key but
  /// only hide "hoa", "association" or "maintenance" keys.
  static const _consumedFuzzy = {
    'Furnishing': ['furnish'],
    'Pets': ['pet'],
    'Fees': ['hoa', 'association', 'maintenance'],
    'Lot': ['lot', 'land', 'plot'],
  };
}

String normalizeMetadataKey(String raw) => raw
    .trim()
    .toLowerCase()
    .replaceAll('-', '_')
    .replaceAll(RegExp(r'\s+'), '_');

String formatMetadataKey(String raw) =>
    titleCase(raw.replaceAll('_', ' ').replaceAll('-', ' ').trim());

String formatMetadataValue(Object? value) {
  if (value == null) return '-';
  if (value is bool) return value ? 'Yes' : 'No';
  if (value is int) return value.toString();
  if (value is num) return NumberFormat('#,##0.##', 'en_US').format(value);
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return '-';
    final parsed = DateTime.tryParse(trimmed);
    return parsed == null ? trimmed : DateFormat.yMMMd().format(parsed);
  }
  return value.toString();
}

String titleCase(String value) => value
    .split(RegExp(r'\s+'))
    .map((w) => w.trim())
    .where((w) => w.isNotEmpty)
    .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
    .join(' ');

/// "just now", "5m ago", "3h ago", "2d ago", "4mo ago" or "1y ago".
String formatTimeAgo(DateTime value, {DateTime? now}) {
  final diff = (now ?? DateTime.now()).difference(value);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inHours < 1) return '${diff.inMinutes}m ago';
  if (diff.inDays < 1) return '${diff.inHours}h ago';
  if (diff.inDays < 30) return '${diff.inDays}d ago';
  final months = (diff.inDays / 30).floor();
  if (months < 12) return '${months}mo ago';
  return '${(diff.inDays / 365).floor()}y ago';
}
