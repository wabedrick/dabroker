import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/notifications/models/notification_counters.dart';
import 'package:broker_app/features/notifications/repositories/notification_repository.dart';

final notificationRepositoryProvider = Provider<NotificationRepository>((ref) {
  final client = ref.watch(dioClientProvider);
  return NotificationRepository(client);
});

final notificationCountersProvider =
    StateNotifierProvider<
      NotificationCountersNotifier,
      NotificationCountersState
    >((ref) {
      ref.watch(authStateProvider.select((state) => state.user?.id));
      final repository = ref.watch(notificationRepositoryProvider);
      final notifier = NotificationCountersNotifier(repository);
      notifier.fetchCounters();
      return notifier;
    });

class NotificationCountersState {
  const NotificationCountersState({
    this.counters,
    this.isLoading = false,
    this.error,
    this.hasInitialized = false,
  });

  static const _sentinel = Object();
  final NotificationCounters? counters;
  final bool isLoading;
  final String? error;
  final bool hasInitialized;

  NotificationCountersState copyWith({
    NotificationCounters? counters,
    bool? isLoading,
    Object? error = _sentinel,
    bool? hasInitialized,
  }) {
    return NotificationCountersState(
      counters: counters ?? this.counters,
      isLoading: isLoading ?? this.isLoading,
      error: error == _sentinel ? this.error : error as String?,
      hasInitialized: hasInitialized ?? this.hasInitialized,
    );
  }
}

class NotificationCountersNotifier
    extends StateNotifier<NotificationCountersState> {
  NotificationCountersNotifier(this._repository)
    : super(const NotificationCountersState());

  final NotificationRepository _repository;
  Future<void>? _inFlight;

  Future<void> fetchCounters({bool force = false}) {
    if (!mounted) return Future.value();
    if (_inFlight != null) return _inFlight!;
    if (state.hasInitialized && !force) return Future.value();
    return _inFlight = _fetch();
  }

  Future<void> _fetch() async {
    state = state.copyWith(isLoading: true, error: null, hasInitialized: true);

    try {
      final counters = await _repository.fetchCounters();
      if (!mounted) return;
      state = state.copyWith(counters: counters, isLoading: false);
    } catch (error) {
      if (!mounted) return;
      state = state.copyWith(isLoading: false, error: error.toString());
    } finally {
      _inFlight = null;
    }
  }

  Future<void> refresh() => fetchCounters(force: true);

  // An earlier fetch may have captured the count before a read was saved.
  Future<void> refreshAfterRead() async {
    if (_inFlight != null) await _inFlight;
    if (mounted) await refresh();
  }
}
