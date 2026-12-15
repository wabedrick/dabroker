import 'dart:async';
import 'package:broker_app/features/marketplace/models/subscription.dart';
import 'package:broker_app/features/marketplace/repositories/subscription_repository.dart';

class SubscriptionTestRepository implements SubscriptionRepository {
  final overviews =
      <({SubscriptionScope scope, Completer<SubscriptionOverview> result})>[];
  final pages =
      <
        ({
          SubscriptionScope scope,
          int page,
          Completer<SubscriptionHistoryPage> result,
        })
      >[];
  final cancellations = <({String id, Completer<void> result})>[];
  final options =
      <
        ({
          SubscriptionScope scope,
          Completer<SubscriptionListingOptions> result,
        })
      >[];
  final selections =
      <({SubscriptionScope scope, List<String> ids, Completer<void> result})>[];

  @override
  Future<SubscriptionOverview> overview(SubscriptionScope scope) {
    final result = Completer<SubscriptionOverview>();
    overviews.add((scope: scope, result: result));
    return result.future;
  }

  @override
  Future<SubscriptionHistoryPage> history(
    SubscriptionScope scope, {
    required int page,
  }) {
    final result = Completer<SubscriptionHistoryPage>();
    pages.add((scope: scope, page: page, result: result));
    return result.future;
  }

  @override
  Future<void> cancel(String id) {
    final result = Completer<void>();
    cancellations.add((id: id, result: result));
    return result.future;
  }

  @override
  Future<SubscriptionListingOptions> listingOptions(SubscriptionScope scope) {
    final result = Completer<SubscriptionListingOptions>();
    options.add((scope: scope, result: result));
    return result.future;
  }

  @override
  Future<void> selectListings(SubscriptionScope scope, List<String> ids) {
    final result = Completer<void>();
    selections.add((scope: scope, ids: ids, result: result));
    return result.future;
  }
}
