import 'dart:async';

import 'package:broker_app/core/errors/request_failure.dart';
import 'package:broker_app/data/models/booking.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/bookings/providers/booking_provider.dart';
import 'package:broker_app/features/bookings/repositories/booking_repository.dart';
import 'package:broker_app/features/bookings/repositories/saved_bookings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final bookingRecordProvider = FutureProvider.autoDispose
    .family<Booking, String>((ref, id) async {
      final userId = ref.watch(authStateProvider.select((s) => s.user?.id));
      if (userId == null) throw StateError('Sign in to view this booking.');
      final saved = ref.watch(savedBookingsProvider);
      try {
        final booking = await ref
            .watch(bookingRepositoryProvider)
            .getBooking(id);
        unawaited(saved?.save([booking]));
        return booking;
      } on RequestFailure catch (failure) {
        // The server answered: this account may no longer see the booking.
        if (failure.statusCode case 403 || 404) unawaited(saved?.remove(id));
        rethrow;
      }
    });

/// The copy on this phone, for showing a booking that could not be loaded.
/// It is read again after each attempt to load the current record.
final savedBookingProvider = FutureProvider.autoDispose
    .family<SavedBooking?, String>((ref, id) async {
      ref.watch(bookingRecordProvider(id));
      return ref.watch(savedBookingsProvider)?.find(id);
    });

final bookingDecisionProvider = StateNotifierProvider.autoDispose
    .family<BookingDecisionNotifier, AsyncValue<void>, String>((ref, id) {
      final userId = ref.watch(authStateProvider.select((s) => s.user?.id));
      return BookingDecisionNotifier(
        ref.watch(bookingRepositoryProvider),
        id,
        userId,
        onUpdated: (booking) {
          unawaited(ref.read(savedBookingsProvider)?.save([booking]));
          ref.invalidate(bookingRecordProvider(id));
          for (final provider in [myBookingsProvider, hostBookingsProvider]) {
            if (ref.exists(provider)) {
              ref.read(provider.notifier).replace(booking);
            }
          }
        },
      );
    });

class BookingDecisionNotifier extends StateNotifier<AsyncValue<void>> {
  BookingDecisionNotifier(
    this.repository,
    this.id,
    this.actorId, {
    this.onUpdated,
  }) : super(const AsyncData(null));
  final BookingRepository repository;
  final String id;
  final int? actorId;
  final void Function(Booking)? onUpdated;
  Future<Booking?> decide(
    String status,
    Future<bool> Function(Booking) confirm, {
    String? Function()? reason,
  }) async {
    if (!mounted || state.isLoading || actorId == null) return null;
    state = const AsyncLoading();
    try {
      final fresh = await repository.getBooking(id);
      if (!mounted) return null;
      if (fresh.publicId != id) {
        throw const FormatException('Unexpected booking response');
      }
      final host = fresh.lodging?.hostId == actorId;
      final guest = fresh.userId == actorId;
      if (fresh.status == status &&
          (host || (guest && status == 'cancelled'))) {
        state = const AsyncData(null);
        onUpdated?.call(fresh);
        return fresh;
      }
      final allowed = switch (status) {
        'confirmed' => host && fresh.status == 'pending',
        'completed' => host && fresh.status == 'confirmed',
        'cancelled' =>
          (guest || host) && ['pending', 'confirmed'].contains(fresh.status),
        _ => false,
      };
      if (!allowed) {
        throw StateError(
          'This action is no longer available. Refresh the reservation.',
        );
      }
      if (!await confirm(fresh)) {
        if (mounted) state = const AsyncData(null);
        return null;
      }
      if (!mounted) return null;
      final updated = await repository.updateBookingStatus(
        id,
        status,
        reason: reason?.call(),
      );
      if (!mounted) return null;
      if (updated.publicId != id) {
        throw const FormatException('Unexpected booking response');
      }
      state = const AsyncData(null);
      onUpdated?.call(updated);
      return updated;
    } catch (error, stack) {
      if (mounted) state = AsyncError(error, stack);
      return null;
    }
  }
}
