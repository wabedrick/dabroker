import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/bookings/providers/booking_list_provider.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/data/models/booking.dart';
import 'package:broker_app/features/bookings/repositories/booking_repository.dart';
import 'package:broker_app/features/bookings/repositories/saved_bookings.dart';
import 'package:broker_app/features/bookings/providers/saved_bookings_lock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:broker_app/features/bookings/repositories/booking_api_client.dart';

final bookingApiClientProvider = Provider<BookingApiClient>((ref) {
  final client = ref.watch(dioClientProvider);
  return BookingApiClient(client.dio);
});

final bookingRepositoryProvider = Provider<BookingRepository>((ref) {
  final apiClient = ref.watch(bookingApiClientProvider);
  return BookingRepository(apiClient);
});

/// The signed-in account's saved trips, or null when signed out.
final savedBookingsProvider = Provider<SavedBookings?>((ref) {
  final userId = ref.watch(authStateProvider.select((s) => s.user?.id));
  return userId == null ? null : SavedBookings(userId);
});

final bookingListsProvider = StateNotifierProvider.autoDispose
    .family<BookingListNotifier, BookingListState, bool>((ref, host) {
      final userId = ref.watch(authStateProvider.select((s) => s.user?.id));
      final notifier = BookingListNotifier(
        ref.watch(bookingRepositoryProvider),
        host,
        enabled: userId != null,
        saved: host ? null : ref.watch(savedBookingsProvider),
        unlocked:
            !host &&
            ref.read(savedBookingsLockProvider) == SavedBookingsLock.unlocked,
      );
      if (!host) {
        ref.listen(
          savedBookingsLockProvider.select(
            (lock) => lock == SavedBookingsLock.unlocked,
          ),
          (_, unlocked) => notifier.setUnlocked(unlocked),
        );
      }
      return notifier;
    });
final myBookingsProvider = bookingListsProvider(false);
final hostBookingsProvider = bookingListsProvider(true);
typedef BookingScope = ({bool host, String? lodgingId});
final bookingRowsProvider = Provider.autoDispose
    .family<List<Booking>, BookingScope>((ref, scope) {
      final items = ref.watch(
        bookingListsProvider(scope.host).select((s) => s.items),
      );
      return List.unmodifiable(
        items.where(
          (b) =>
              scope.lodgingId == null ||
              b.lodging?.id == scope.lodgingId ||
              b.lodgingId.toString() == scope.lodgingId,
        ),
      );
    });
final bookingProvider =
    StateNotifierProvider<BookingNotifier, AsyncValue<void>>((ref) {
      ref.watch(authStateProvider.select((s) => s.user?.id));
      final repository = ref.watch(bookingRepositoryProvider);
      return BookingNotifier(repository);
    });

class BookingNotifier extends StateNotifier<AsyncValue<void>> {
  final BookingRepository _repository;

  BookingNotifier(this._repository) : super(const AsyncValue.data(null));

  Future<Booking?> createBooking(Map<String, dynamic> data) async {
    if (!mounted || state.isLoading) return null;
    state = const AsyncValue.loading();
    try {
      final booking = await _repository.createBooking(data);
      if (!mounted) return null;
      state = const AsyncValue.data(null);
      return booking;
    } catch (e, st) {
      if (mounted) state = AsyncValue.error(e, st);
      return null;
    }
  }

  Future<bool> updateStatus(String id, String status) async {
    if (!mounted || state.isLoading) return false;
    state = const AsyncValue.loading();
    try {
      await _repository.updateBookingStatus(id, status);
      if (!mounted) return false;
      state = const AsyncValue.data(null);
      return true;
    } catch (e, st) {
      if (mounted) state = AsyncValue.error(e, st);
      return false;
    }
  }
}
