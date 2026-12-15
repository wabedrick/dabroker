import 'dart:async';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/properties/providers/property_list_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/listing_organization.dart';
import '../repositories/dio_subscription_repository.dart';
import '../repositories/subscription_repository.dart';
import 'subscription_controller.dart';

final subscriptionRepositoryProvider = Provider<SubscriptionRepository>(
  (ref) => DioSubscriptionRepository(ref.watch(dioClientProvider).dio),
);

typedef SubscriptionsKey = ({
  Object route,
  String country,
  ListingOrganization? organization,
});
typedef ListingSelectionKey = ({
  Object route,
  String country,
  String? organization,
});

void _refreshProperties(Ref ref) {
  if (ref.exists(propertyListProvider)) {
    unawaited(ref.read(propertyListProvider.notifier).refresh());
  }
}

final subscriptionsProvider = StateNotifierProvider.autoDispose
    .family<SubscriptionsController, SubscriptionsState, SubscriptionsKey>((
      ref,
      key,
    ) {
      ref.watch(authStateProvider.select((state) => state.user?.id));
      final controller = SubscriptionsController(
        ref.watch(subscriptionRepositoryProvider),
        country: key.country,
        organization: key.organization,
        onPlanChanged: () => _refreshProperties(ref),
      );
      controller.load();
      return controller;
    });

final listingSelectionProvider = StateNotifierProvider.autoDispose
    .family<
      ListingSelectionController,
      ListingSelectionState,
      ListingSelectionKey
    >((ref, key) {
      ref.watch(authStateProvider.select((state) => state.user?.id));
      final controller = ListingSelectionController(
        ref.watch(subscriptionRepositoryProvider),
        (country: key.country, organization: key.organization),
        onSaved: () => _refreshProperties(ref),
      );
      controller.load();
      return controller;
    });
