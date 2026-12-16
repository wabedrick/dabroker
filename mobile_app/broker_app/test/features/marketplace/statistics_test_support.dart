import 'dart:async';
import 'package:broker_app/features/marketplace/models/owner_statistics.dart';
import 'package:broker_app/features/marketplace/models/subscription.dart';
import 'package:broker_app/features/marketplace/repositories/owner_statistics_repository.dart';

OwnerStatisticsPage statisticsPage({
  String id = 'property',
  int page = 1,
  int lastPage = 3,
}) => OwnerStatisticsPage(
  items: [
    OwnerListingStatistics(
      id: id,
      title: 'Kampala house',
      status: 'approved',
      enquiries: 12,
      saves: 3,
    ),
  ],
  page: page,
  lastPage: lastPage,
);

class StatisticsTestRepository implements OwnerStatisticsRepository {
  final requests =
      <
        ({
          SubscriptionScope scope,
          int days,
          int page,
          Completer<OwnerStatisticsPage> result,
        })
      >[];
  @override
  Future<OwnerStatisticsPage> fetch(
    SubscriptionScope scope, {
    required int days,
    required int page,
  }) {
    final result = Completer<OwnerStatisticsPage>();
    requests.add((scope: scope, days: days, page: page, result: result));
    return result.future;
  }
}
