import 'package:broker_app/core/utils/money_format.dart';
import 'package:broker_app/data/models/lodging.dart';

/// A detail-page amount: whole units unless there are cents.
String detailMoney(num? amount, String? currency) => formatMoney(
  amount,
  currency,
  compact: false,
  fractionDigits: amount != null && amount.remainder(1) != 0 ? 2 : 0,
);

/// Text the lodging detail page derives from the listing. Pure and
/// Flutter-free so the rules can be unit tested.
class LodgingDetailFacts {
  const LodgingDetailFacts(this.lodging, {this.isHost = false});

  final Lodging lodging;

  /// The signed-in account hosts this lodging, so it manages rather than
  /// books or reviews it.
  final bool isHost;

  static bool hostedBy(Lodging lodging, int? userId) =>
      userId != null &&
      (lodging.host?.id == userId || lodging.hostId == userId);

  static const _types = {
    'hotel': 'Hotel',
    'lodge': 'Lodge',
    'guest_house': 'Guesthouse',
    'guesthouse': 'Guesthouse',
    'resort': 'Resort',
    'villa': 'Villa',
    'cabin': 'Cabin',
    'campsite': 'Campsite',
    'bnb': 'B&B',
  };

  String get category => _types[lodging.type] ?? 'Lodging';

  String get location => [
    lodging.city,
    lodging.country,
  ].whereType<String>().where((value) => value.isNotEmpty).join(', ');

  String get price => lodging.pricePerNight == null
      ? 'Price on request'
      : '${detailMoney(lodging.pricePerNight, lodging.currency)} / night';

  List<String> get badges {
    final checks = lodging.identityChecks;
    return [
      if (lodging.host?.isSuperhost == true) 'Superhost',
      if (checks?.identityVerified == true) 'Verified listing manager',
      if (checks?.physicallyInspected == true) 'Physically inspected',
      if (checks?.organizationVerified == true) 'Verified organization',
      if (lodging.ownershipEvidenceReviewed) 'Ownership evidence reviewed',
    ];
  }

  String get rating {
    final count = lodging.ratingsCount;
    if (count <= 0) return 'Not yet reviewed';
    return '★ ${lodging.averageRating.toStringAsFixed(1)} · $count ${count == 1 ? 'review' : 'reviews'}';
  }

  List<({String label, String value})> get glance => [
    if (lodging.maxGuests != null)
      (label: 'Capacity per room', value: 'Up to ${lodging.maxGuests} guests'),
    if (lodging.totalRooms != null)
      (label: 'Rooms at this property', value: '${lodging.totalRooms}'),
    if (lodging.checkInTime != null)
      (label: 'Check-in', value: 'From ${lodging.checkInTime}'),
    (
      label: 'Listing availability',
      value: lodging.isAvailable == false
          ? 'Currently unavailable'
          : 'Check your dates',
    ),
  ];

  String get description => lodging.description?.trim().isNotEmpty == true
      ? lodging.description!
      : 'No description provided yet.';

  /// Short descriptions are shown whole, without a "Read more" toggle.
  bool get descriptionCollapses => (lodging.description?.length ?? 0) > 150;
}
