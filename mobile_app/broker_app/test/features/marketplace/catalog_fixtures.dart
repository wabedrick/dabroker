import 'dart:async';
import 'package:broker_app/features/marketplace/models/marketplace_catalog.dart';
import 'package:broker_app/features/marketplace/models/subscription.dart';
import 'package:broker_app/features/marketplace/repositories/catalog_repository.dart';

Map<String, dynamic> catalogJson() => {
  'country': {'currency_symbol': 'UGX', 'currency_decimals': 0},
  'offers': [
    {
      'code': 'owner-plus',
      'name': 'Owner Plus',
      'kind': 'owner_plan',
      'price_minor': 10000,
      'effective_price_minor': 9000,
      'annual_price_minor': 100000,
      'effective_annual_price_minor': 90000,
      'available_features': ['advanced_statistics'],
      'terms': {
        'active_listings': 10,
        'monthly_boosts': 2,
        'staff_accounts': 3,
        'trial_days': 7,
      },
    },
  ],
  'configured_features': {
    'included_property_boosts': true,
    'subscription_enforcement': true,
    'subscription_purchases': true,
  },
  'checkout_available': false,
  'sandbox_checkout_available': true,
};

MarketplaceCatalog testCatalog({
  bool purchases = true,
  bool sandbox = true,
  bool free = false,
  bool annual = true,
  int trialDays = 7,
  String kind = 'owner_plan',
}) => MarketplaceCatalog(
  currency: const CatalogCurrency(symbol: 'UGX', decimals: 0),
  offers: [
    CatalogOffer(
      code: 'owner-plus',
      name: 'Owner Plus',
      kind: kind,
      price: BigInt.from(free ? 0 : 9000),
      annualPrice: annual ? BigInt.from(90000) : null,
      trialDays: trialDays,
      features: ['advanced_statistics'],
    ),
  ],
  purchasesEnabled: purchases,
  sandboxCheckoutAvailable: sandbox,
);

class CatalogTestRepository implements CatalogRepository {
  final markets = <Completer<List<CatalogMarket>>>[];
  final catalogs = <({String country, Completer<MarketplaceCatalog> result})>[];
  final checkouts =
      <
        ({
          SubscriptionScope scope,
          String plan,
          SubscriptionInterval interval,
          String key,
          Completer<void> result,
        })
      >[];
  final trials = <({String country, String plan, Completer<void> result})>[];
  @override
  Future<List<CatalogMarket>> countries() {
    final result = Completer<List<CatalogMarket>>();
    markets.add(result);
    return result.future;
  }

  @override
  Future<MarketplaceCatalog> catalog(String country) {
    final result = Completer<MarketplaceCatalog>();
    catalogs.add((country: country, result: result));
    return result.future;
  }

  @override
  Future<void> checkout(
    SubscriptionScope scope, {
    required String plan,
    required SubscriptionInterval interval,
    required String idempotencyKey,
  }) {
    final result = Completer<void>();
    checkouts.add((
      scope: scope,
      plan: plan,
      interval: interval,
      key: idempotencyKey,
      result: result,
    ));
    return result.future;
  }

  @override
  Future<void> startTrial({required String country, required String plan}) {
    final result = Completer<void>();
    trials.add((country: country, plan: plan, result: result));
    return result.future;
  }
}

const testMarkets = [
  CatalogMarket(code: 'UG', name: 'Uganda'),
  CatalogMarket(code: 'KE', name: 'Kenya'),
];
