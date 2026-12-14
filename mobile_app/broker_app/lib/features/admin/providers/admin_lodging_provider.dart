import 'package:broker_app/core/auth/administration_access.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/admin_repository.dart';
import 'admin_dashboard_provider.dart';

class AdminLodgingState {
  const AdminLodgingState({
    this.items = const [],
    this.loading = false,
    this.refreshing = false,
    this.loadingMore = false,
    this.page = 0,
    this.hasMore = false,
    this.error,
  });
  final List<Lodging> items;
  final bool loading, refreshing, loadingMore, hasMore;
  final int page;
  final Object? error;
}

final adminLodgingsProvider = StateNotifierProvider.autoDispose
    .family<AdminLodgingsNotifier, AdminLodgingState, String?>((ref, status) {
      final actor = ref.watch(
        authStateProvider.select(
          (s) => (s.user?.id, canAccessAdministration(s.user)),
        ),
      );
      return AdminLodgingsNotifier(
        ref.watch(adminRepositoryProvider),
        status,
        allowed: actor.$2,
      );
    });

class AdminLodgingsNotifier extends StateNotifier<AdminLodgingState> {
  AdminLodgingsNotifier(this.repository, this.status, {this.allowed = true})
    : super(const AdminLodgingState()) {
    if (allowed) load();
  }
  final AdminRepository repository;
  final String? status;
  final bool allowed;
  int _generation = 0;
  Future<void> load({bool more = false}) async {
    if (!mounted ||
        !allowed ||
        (more &&
            (state.loading ||
                state.refreshing ||
                state.loadingMore ||
                !state.hasMore))) {
      return;
    }
    final generation = more ? _generation : ++_generation;
    final previous = state;
    final page = more ? state.page + 1 : 1;
    state = AdminLodgingState(
      items: previous.items,
      loading: previous.items.isEmpty,
      refreshing: !more && previous.items.isNotEmpty,
      loadingMore: more,
      page: more ? previous.page : 0,
      hasMore: more && previous.hasMore,
    );
    try {
      final response = await repository.fetchLodgings(
        page: page,
        status: status,
      );
      if (!mounted || generation != _generation) return;
      if (response.meta.currentPage != page) {
        throw const FormatException('Unexpected lodging page.');
      }
      final items = {
        if (more)
          for (final item in previous.items) item.id: item,
        for (final item in response.data) item.id: item,
      };
      state = AdminLodgingState(
        items: List.unmodifiable(items.values),
        page: page,
        hasMore: response.meta.hasMore,
      );
    } catch (error) {
      if (!mounted || generation != _generation) return;
      state = AdminLodgingState(
        items: previous.items,
        error: error,
        page: more ? previous.page : 0,
        hasMore: more && previous.hasMore,
      );
    }
  }
}

final adminLodgingActionProvider = StateNotifierProvider.autoDispose
    .family<AdminLodgingAction, AsyncValue<void>, String>((ref, id) {
      final actor = ref.watch(
        authStateProvider.select(
          (s) => (s.user?.id, canAccessAdministration(s.user)),
        ),
      );
      return AdminLodgingAction(
        ref.watch(adminRepositoryProvider),
        id,
        allowed: actor.$2,
        onChanged: () {
          ref.invalidate(adminLodgingsProvider);
          ref.invalidate(adminDashboardStatsProvider);
        },
      );
    });

class AdminLodgingAction extends StateNotifier<AsyncValue<void>> {
  AdminLodgingAction(
    this.repository,
    this.id, {
    required this.allowed,
    this.onChanged,
  }) : super(const AsyncValue.data(null));
  final AdminRepository repository;
  final String id;
  final bool allowed;
  final void Function()? onChanged;
  Future<bool> decide({String? reason}) async {
    if (!mounted || state.isLoading || !allowed) return false;
    state = const AsyncValue.loading();
    try {
      if (reason == null) {
        await repository.approveLodging(id);
      } else {
        await repository.rejectLodging(id, reason);
      }
      if (!mounted) return false;
      state = const AsyncValue.data(null);
      onChanged?.call();
      return true;
    } catch (error, stack) {
      if (mounted) state = AsyncValue.error(error, stack);
      return false;
    }
  }
}
