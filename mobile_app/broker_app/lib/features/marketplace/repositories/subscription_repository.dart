import '../models/subscription.dart';

abstract interface class SubscriptionRepository {
  Future<SubscriptionOverview> overview(SubscriptionScope scope);
  Future<SubscriptionHistoryPage> history(
    SubscriptionScope scope, {
    required int page,
  });
  Future<void> cancel(String id);
  Future<SubscriptionListingOptions> listingOptions(SubscriptionScope scope);
  Future<void> selectListings(SubscriptionScope scope, List<String> ids);
}
