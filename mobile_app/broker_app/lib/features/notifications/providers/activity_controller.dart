import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/account_activity.dart';
import '../repositories/activity_repository.dart';

class ActivityState {
  ActivityState({
    Iterable<AccountActivity> items = const [],
    this.page = 0,
    this.lastPage = 1,
    this.loading = true,
    this.error,
    this.loadingMore = false,
    this.moreError,
  }) : items = List.unmodifiable(items);
  final List<AccountActivity> items;
  final int page;
  final int lastPage;
  final bool loading;

  /// Set when the first page could not be loaded.
  final String? error;
  final bool loadingMore;

  /// Set when a later page failed; loaded entries stay visible.
  final String? moreError;

  bool get hasMore => page < lastPage;
  bool get hasUnread => items.any((item) => !item.isRead);

  ActivityState copyWith({
    Iterable<AccountActivity>? items,
    int? page,
    int? lastPage,
    bool? loading,
    String? Function()? error,
    bool? loadingMore,
    String? Function()? moreError,
  }) => ActivityState(
    items: items ?? this.items,
    page: page ?? this.page,
    lastPage: lastPage ?? this.lastPage,
    loading: loading ?? this.loading,
    error: error == null ? this.error : error(),
    loadingMore: loadingMore ?? this.loadingMore,
    moreError: moreError == null ? this.moreError : moreError(),
  );
}

class ActivityController extends StateNotifier<ActivityState> {
  ActivityController(
    this._repository, {
    this.onReadChanged,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now,
       super(ActivityState());
  final ActivityRepository _repository;

  /// Called after read state changes so unread counters can refresh.
  final void Function()? onReadChanged;
  final DateTime Function() _now;
  int _generation = 0;

  static String _message(Object error) => error is ActivityFailure
      ? error.message
      : 'Could not load your notifications. Please try again.';

  Future<void> load() async {
    if (!mounted) return;
    final generation = ++_generation;
    state = state.copyWith(
      loading: true,
      error: () => null,
      moreError: () => null,
      loadingMore: false,
    );
    try {
      final page = await _repository.fetch(page: 1);
      if (!mounted || generation != _generation) return;
      state = ActivityState(
        items: page.items,
        page: page.page,
        lastPage: page.lastPage,
        loading: false,
      );
    } catch (error) {
      if (!mounted || generation != _generation) return;
      state = state.copyWith(loading: false, error: () => _message(error));
    }
  }

  Future<void> loadMore() async {
    if (!mounted || state.loading || state.loadingMore || !state.hasMore) {
      return;
    }
    final generation = _generation;
    state = state.copyWith(loadingMore: true, moreError: () => null);
    try {
      final page = await _repository.fetch(page: state.page + 1);
      if (!mounted || generation != _generation) return;
      final known = state.items.map((item) => item.id).toSet();
      state = state.copyWith(
        items: [
          ...state.items,
          ...page.items.where((item) => !known.contains(item.id)),
        ],
        page: page.page,
        lastPage: page.lastPage,
        loadingMore: false,
      );
    } catch (error) {
      if (!mounted || generation != _generation) return;
      state = state.copyWith(
        loadingMore: false,
        moreError: () => _message(error),
      );
    }
  }

  /// Marks one entry read. The change shows immediately and is undone if the
  /// server does not accept it.
  Future<void> markRead(String id) async {
    final index = state.items.indexWhere((item) => item.id == id);
    if (!mounted || index < 0 || state.items[index].isRead) return;
    final before = state.items;
    state = state.copyWith(
      items: [
        for (final item in before)
          item.id == id ? item.markedRead(_now()) : item,
      ],
    );
    try {
      await _repository.markRead(id);
      onReadChanged?.call();
    } catch (_) {
      if (!mounted) return;
      state = state.copyWith(
        items: [
          for (final item in state.items) item.id == id ? before[index] : item,
        ],
      );
    }
  }

  Future<bool> markAllRead() async {
    if (!mounted || !state.hasUnread) return false;
    final before = state.items;
    final at = _now();
    state = state.copyWith(
      items: [for (final item in before) item.markedRead(at)],
    );
    try {
      await _repository.markAllRead();
      onReadChanged?.call();
      return true;
    } catch (_) {
      if (mounted) state = state.copyWith(items: before);
      return false;
    }
  }
}
