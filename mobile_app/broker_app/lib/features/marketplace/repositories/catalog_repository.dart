import '../models/marketplace_catalog.dart';
import '../models/subscription.dart';

abstract interface class CatalogRepository {
  Future<List<CatalogMarket>> countries();
  Future<MarketplaceCatalog> catalog(String country);
  Future<void> checkout(
    SubscriptionScope scope, {
    required String plan,
    required SubscriptionInterval interval,
    required String idempotencyKey,
  });
  Future<void> startTrial({required String country, required String plan});
}
