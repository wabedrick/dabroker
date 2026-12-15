import 'dart:async';
import 'package:broker_app/features/marketplace/models/marketplace_money.dart';
import 'package:broker_app/features/marketplace/models/promotion.dart';
import 'package:broker_app/features/marketplace/repositories/promotion_repository.dart';

Map<String, dynamic> promotionCatalogJson() => {
  'property': {'title': 'Kampala apartment'},
  'country': {'currency': 'KES', 'currency_decimals': 2},
  'included_boost': {
    'can_reserve': true,
    'remaining': '2',
    'allowance': '3',
    'duration_days': '2',
    'resets_at': '2027-01-01T00:00:00Z',
    'subscription_ends_at': '2027-01-05T00:00:00Z',
    'plan_name': 'Owner Plus',
  },
  'offers': [
    {
      'code': 'featured',
      'name': 'Featured',
      'price_minor': '125050',
      'terms': {'duration_days': 3, 'placement': 'featured'},
    },
  ],
  'sandbox_checkout_available': true,
};

PromotionCatalog promotionCatalog({
  bool eligible = true,
  bool sandbox = true,
}) => PromotionCatalog(
  title: 'Kampala apartment',
  sandboxCheckoutAvailable: sandbox,
  boost: IncludedBoost(
    canReserve: eligible,
    allowance: 3,
    remaining: eligible ? 2 : 0,
    durationDays: 2,
    resetsAt: DateTime(2027, 1, 1),
    subscriptionEndsAt: DateTime(2027, 1, 5),
  ),
  packages: [
    PromotionPackage(
      code: 'featured',
      name: 'Featured',
      durationDays: 3,
      placement: 'featured',
      price: MarketplaceMoney(
        minorUnits: BigInt.from(125050),
        currency: 'KES',
        decimals: 2,
      ),
    ),
  ],
);

PromotionPage promotionPage({
  int page = 1,
  int lastPage = 2,
  List<String> ids = const ['a'],
}) => PromotionPage(
  page: page,
  lastPage: lastPage,
  items: ids.map(
    (id) => PromotionCampaign(id: id, state: 'active', impressions: 12),
  ),
);

class PromotionTestRepository implements PromotionRepository {
  final catalogs = <({String property, Completer<PromotionCatalog> result})>[];
  final pages =
      <({String property, int page, Completer<PromotionPage> result})>[];
  final reserves =
      <
        ({String property, String key, DateTime? start, Completer<void> result})
      >[];
  final checkouts =
      <
        ({
          String property,
          String package,
          String key,
          DateTime? start,
          Completer<void> result,
        })
      >[];
  @override
  Future<PromotionCatalog> catalog(String propertyId) {
    final result = Completer<PromotionCatalog>();
    catalogs.add((property: propertyId, result: result));
    return result.future;
  }

  @override
  Future<PromotionPage> history(String propertyId, {required int page}) {
    final result = Completer<PromotionPage>();
    pages.add((property: propertyId, page: page, result: result));
    return result.future;
  }

  @override
  Future<void> reserve(
    String propertyId, {
    required String key,
    DateTime? start,
  }) {
    final result = Completer<void>();
    reserves.add((
      property: propertyId,
      key: key,
      start: start,
      result: result,
    ));
    return result.future;
  }

  @override
  Future<void> checkout(
    String propertyId, {
    required String package,
    required String key,
    DateTime? start,
  }) {
    final result = Completer<void>();
    checkouts.add((
      property: propertyId,
      package: package,
      key: key,
      start: start,
      result: result,
    ));
    return result.future;
  }
}
