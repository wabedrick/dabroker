import '../models/owner_statistics.dart';
import '../models/subscription.dart';

abstract interface class OwnerStatisticsRepository {
  Future<OwnerStatisticsPage> fetch(
    SubscriptionScope scope, {
    required int days,
    required int page,
  });
}
