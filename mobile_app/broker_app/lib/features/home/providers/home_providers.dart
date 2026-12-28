import 'dart:async';

import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/auctions/models/auction.dart';
import 'package:broker_app/features/auctions/repositories/auction_repository.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/bookings/providers/booking_provider.dart';
import 'package:broker_app/features/home/models/next_step.dart';
import 'package:broker_app/features/lodgings/providers/lodging_list_provider.dart';
import 'package:broker_app/features/properties/models/property_query_params.dart';
import 'package:broker_app/features/properties/providers/property_discovery_providers.dart';
import 'package:broker_app/features/properties/providers/property_list_provider.dart';
import 'package:broker_app/features/saved_listings/providers/saved_listing_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Home shows every currency, each listing in its own.
const _anyListing = PropertyQueryParams(currency: null);

/// Hearts on the cards belong to the signed-in account.
void _watchAccount(Ref ref) =>
    ref.watch(authStateProvider.select((state) => state.user?.id));

// Each section loads by itself, so one failure leaves the others in place.

final homeFeaturedProvider = FutureProvider.autoDispose<List<Property>>((ref) {
  _watchAccount(ref);
  return ref
      .watch(promotedPropertyRepositoryProvider)
      .promoted(_anyListing.toQueryParameters());
});

/// Best rated first, which is the server's own order.
final homeStaysProvider = FutureProvider.autoDispose<List<Lodging>>((
  ref,
) async {
  _watchAccount(ref);
  final page = await ref
      .watch(lodgingRepositoryProvider)
      .fetchLodgings(page: 1, perPage: 8, currency: null);
  return page.data.take(8).toList(growable: false);
});

final homeAuctionsProvider = FutureProvider.autoDispose<List<Auction>>((
  ref,
) async {
  _watchAccount(ref);
  final page = await ref
      .watch(auctionRepositoryProvider)
      .getAuctionPage(status: 'live');
  return page.items.take(6).toList(growable: false);
});

final homeLatestProvider = FutureProvider.autoDispose<List<Property>>((
  ref,
) async {
  _watchAccount(ref);
  final page = await ref
      .watch(propertyRepositoryProvider)
      .fetchProperties(page: 1, perPage: 5, params: _anyListing);
  return page.data.take(5).toList(growable: false);
});

/// Null for guests, for accounts with nothing coming up, and while bookings
/// are only copies saved on this phone, which stay behind the screen lock.
final homeNextStepProvider = Provider.autoDispose<NextStep?>((ref) {
  final signedIn = ref.watch(
    authStateProvider.select((state) => state.user != null),
  );
  if (!signedIn) return null;
  final bookings = ref.watch(myBookingsProvider);
  return bookings.savedAt != null
      ? null
      : NextStep.of(bookings.items, DateTime.now());
});

/// True when nothing on Home could be loaded, usually because the phone is
/// offline.
final homeUnavailableProvider = Provider.autoDispose<bool>(
  (ref) => [
    ref.watch(homeStaysProvider),
    ref.watch(homeAuctionsProvider),
    ref.watch(homeLatestProvider),
  ].every((section) => section.hasError && !section.hasValue),
);

Future<void> refreshHome(WidgetRef ref) async {
  refreshBookingsTab(ref);
  Future<void> settle(Future<Object?> section) =>
      section.then<void>((_) {}, onError: (_) {});
  await Future.wait([
    settle(ref.refresh(homeFeaturedProvider.future)),
    settle(ref.refresh(homeStaysProvider.future)),
    settle(ref.refresh(homeAuctionsProvider.future)),
    settle(ref.refresh(homeLatestProvider.future)),
  ]);
}

void refreshHomeAuctions(WidgetRef ref) {
  if (ref.exists(homeAuctionsProvider)) ref.invalidate(homeAuctionsProvider);
}

void refreshBookingsTab(WidgetRef ref) {
  if (ref.exists(myBookingsProvider)) {
    unawaited(ref.read(myBookingsProvider.notifier).refresh());
  }
}

void refreshSavedTab(WidgetRef ref) {
  if (ref.exists(savedListingsProvider)) {
    unawaited(ref.read(savedListingsProvider.notifier).refresh());
  }
}
