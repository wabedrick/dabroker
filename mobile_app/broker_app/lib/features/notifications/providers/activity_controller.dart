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
    this.markingAll = false,
  }) : items = List.unmodifiable(items);
  final List<AccountActivity> items;
  late final cards = ActivityCardData.group(items);
  final int page;
  final int lastPage;
  final bool loading;

  /// Set when the first page could not be loaded.
  final String? error;
  final bool loadingMore;
  final bool markingAll;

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
    bool? markingAll,
    String? Function()? moreError,
  }) => ActivityState(
    items: items ?? this.items,
    page: page ?? this.page,
    lastPage: lastPage ?? this.lastPage,
    loading: loading ?? this.loading,
    error: error == null ? this.error : error(),
    loadingMore: loadingMore ?? this.loadingMore,
    markingAll: markingAll ?? this.markingAll,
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
  int _readAllVersion = 0;

  // A response started before a successful bulk update may contain stale flags.
  Future<AccountActivityPage> _fetch(int page, int generation) async {
    while (true) {
      final version = _readAllVersion;
      final result = await _repository.fetch(page: page);
      if (!mounted || generation != _generation || version == _readAllVersion) {
        return result;
      }
    }
  }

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
      final page = await _fetch(1, generation);
      if (!mounted || generation != _generation) return;
      final read = {
        for (final item in state.items)
          if (item.isRead) item.id: item,
      };
      state = ActivityState(
        items: [
          for (final item in page.items)
            item.isRead ? item : read[item.id] ?? item,
        ],
        markingAll: state.markingAll,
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
      final page = await _fetch(state.page + 1, generation);
      if (!mounted || generation != _generation) return;
      final known = state.items.map((item) => item.id).toSet();
      state = state.copyWith(
        items: [
          ...state.items,
          ...page.items.where((item) => known.add(item.id)),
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

  Future<void> markRead(String id) => markEntriesRead([id]);

  /// Keep each successful receipt even if another event in the group fails.
  Future<void> markEntriesRead(Iterable<String> ids) async {
    if (!mounted) return;
    final selected = ids.toSet();
    final before = {
      for (final item in state.items)
        if (!item.isRead && selected.contains(item.id)) item.id: item,
    };
    if (before.isEmpty) return;
    final at = _now();
    final pending = before.map((id, item) => MapEntry(id, item.markedRead(at)));
    state = state.copyWith(
      items: [for (final item in state.items) pending[item.id] ?? item],
    );
    final failed = <String>{};
    await Future.wait(
      before.keys.map((id) async {
        try {
          await _repository.markRead(id);
        } catch (_) {
          failed.add(id);
        }
      }),
    );
    if (!mounted) return;
    if (failed.isNotEmpty) {
      state = state.copyWith(
        items: [
          for (final item in state.items)
            failed.contains(item.id) && identical(item, pending[item.id])
                ? before[item.id]!
                : item,
        ],
      );
    }
    if (failed.length < before.length) onReadChanged?.call();
  }

  Future<bool> markAllRead() async {
    if (!mounted ||
        state.markingAll ||
        state.page == 0 ||
        (!state.hasUnread && !state.hasMore)) {
      return false;
    }
    state = state.copyWith(markingAll: true);
    try {
      await _repository.markAllRead();
    } catch (_) {
      if (mounted) state = state.copyWith(markingAll: false);
      return false;
    }
    if (!mounted) return true;
    _readAllVersion++;
    final at = _now();
    state = state.copyWith(
      markingAll: false,
      items: [for (final item in state.items) item.markedRead(at)],
    );
    onReadChanged?.call();
    return true;
  }
}
