import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/properties/providers/property_list_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/saved_listing.dart';
import '../repositories/dio_saved_listings_repository.dart';
import '../repositories/saved_listings_repository.dart';
import 'saved_listing_controller.dart';

final savedListingsRepositoryProvider = Provider<SavedListingsRepository>((
  ref,
) {
  return DioSavedListingsRepository(ref.watch(dioClientProvider).dio);
});

final savedListingProvider =
    StateNotifierProvider.family<
      SavedListingController,
      SavedListingState,
      SavedListingKey
    >((ref, key) {
      ref.watch(authStateProvider.select((state) => state.user?.id));
      return SavedListingController(
        ref.watch(savedListingsRepositoryProvider),
        key,
        onSaved: (saved) {
          if (key.kind == 'properties') {
            ref
                .read(propertyListProvider.notifier)
                .updateFavoriteStatus(key.id, saved);
          }
        },
      );
    });

final savedListingsProvider =
    StateNotifierProvider.autoDispose<
      SavedListingsController,
      SavedListingsState
    >((ref) {
      ref.watch(authStateProvider.select((state) => state.user?.id));
      final controller = SavedListingsController(
        ref.watch(savedListingsRepositoryProvider),
      );
      controller.load();
      return controller;
    });
