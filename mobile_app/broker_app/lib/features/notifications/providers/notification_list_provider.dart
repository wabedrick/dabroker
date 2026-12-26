import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';

import 'package:broker_app/features/notifications/models/notification_item.dart';
import 'package:broker_app/features/notifications/repositories/notification_repository.dart';

import 'notification_counters_provider.dart';

final notificationListProvider =
    StateNotifierProvider<
      NotificationListNotifier,
      Map<NotificationCategory, AsyncValue<List<NotificationItem>>>
    >((ref) {
      ref.watch(authStateProvider.select((state) => state.user?.id));
      final repository = ref.watch(notificationRepositoryProvider);
      return NotificationListNotifier(repository);
    });

class NotificationListNotifier
    extends
        StateNotifier<
          Map<NotificationCategory, AsyncValue<List<NotificationItem>>>
        > {
  NotificationListNotifier(this._repository) : super({});

  final NotificationRepository _repository;
  final _generations = <NotificationCategory, int>{};

  Future<void> load(NotificationCategory category, {bool force = false}) async {
    if (!mounted) return;
    final current = state[category];
    final isStay =
        category == NotificationCategory.bookings ||
        category == NotificationCategory.reservations;
    if (!force &&
        current is AsyncData<List<NotificationItem>> &&
        (!isStay || current.value.isNotEmpty)) {
      return;
    }

    final generation = (_generations[category] ?? 0) + 1;
    _generations[category] = generation;
    state = {...state, category: const AsyncLoading<List<NotificationItem>>()};

    try {
      final items = await _repository.fetchNotifications(category);
      if (!mounted || generation != _generations[category]) return;
      state = {...state, category: AsyncData<List<NotificationItem>>(items)};
    } catch (error, stackTrace) {
      if (!mounted || generation != _generations[category]) return;
      state = {
        ...state,
        category: AsyncError<List<NotificationItem>>(error, stackTrace),
      };
    }
  }

  Future<void> approveBooking(String bookingId) async {
    try {
      await _repository.approveBooking(bookingId);
      try {
        await load(NotificationCategory.reservations, force: true);
      } catch (_) {
        // Ignore reload errors as the action succeeded
      }
    } catch (e) {
      rethrow;
    }
  }

  Future<void> rejectBooking(String bookingId, String reason) async {
    try {
      await _repository.rejectBooking(bookingId, reason);
      try {
        await load(NotificationCategory.reservations, force: true);
      } catch (_) {
        // Ignore reload errors as the action succeeded
      }
    } catch (e) {
      rethrow;
    }
  }
}
