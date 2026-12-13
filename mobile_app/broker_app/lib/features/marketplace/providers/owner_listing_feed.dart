import 'package:flutter_riverpod/flutter_riverpod.dart';

class OwnerListingPage<T> {
  const OwnerListingPage(this.items, this.page, this.lastPage);
  final List<T> items;
  final int page, lastPage;
}

const _unchanged = Object();

class OwnerListingState<T> {
  const OwnerListingState({
    this.items = const [],
    this.page = 0,
    this.lastPage = 1,
    this.loading = true,
    this.refreshing = false,
    this.loadingMore = false,
    this.error,
    this.busyIds = const {},
  });
  final List<T> items;
  final int page, lastPage;
  final bool loading, refreshing, loadingMore;
  final String? error;
  final Set<String> busyIds;
  bool get hasMore => page > 0 && page < lastPage;
  OwnerListingState<T> copyWith({
    List<T>? items,
    int? page,
    int? lastPage,
    bool? loading,
    bool? refreshing,
    bool? loadingMore,
    Object? error = _unchanged,
    Set<String>? busyIds,
  }) => OwnerListingState(
    items: items ?? this.items,
    page: page ?? this.page,
    lastPage: lastPage ?? this.lastPage,
    loading: loading ?? this.loading,
    refreshing: refreshing ?? this.refreshing,
    loadingMore: loadingMore ?? this.loadingMore,
    error: identical(error, _unchanged) ? this.error : error as String?,
    busyIds: busyIds ?? this.busyIds,
  );
}

/// Explicit pages, latest-request wins, and cached rows during refresh failures.
class OwnerListingFeed<T> extends StateNotifier<OwnerListingState<T>> {
  OwnerListingFeed({
    required this.fetch,
    required this.idOf,
    required this.deleteListing,
    required this.updateAvailability,
    this.accept,
    this.onChanged,
  }) : super(OwnerListingState<T>()) {
    refresh();
  }
  final Future<OwnerListingPage<T>> Function(int page) fetch;
  final String Function(T) idOf;
  final Future<void> Function(String id) deleteListing;
  final Future<T> Function(String id, bool value) updateAvailability;
  final bool Function(T)? accept;
  final void Function()? onChanged;
  int _generation = 0;

  Future<void> refresh() async {
    if (!mounted) return;
    final generation = ++_generation;
    state = state.copyWith(
      page: 0,
      lastPage: 1,
      loading: state.items.isEmpty,
      refreshing: state.items.isNotEmpty,
      loadingMore: false,
      error: null,
    );
    try {
      final page = await fetch(1);
      if (!mounted || generation != _generation) return;
      if (page.page != 1) {
        throw const FormatException('Unexpected listing page');
      }
      state = state.copyWith(
        items: _merge([], page.items),
        page: page.page,
        lastPage: page.lastPage,
        loading: false,
        refreshing: false,
        error: null,
      );
    } catch (error) {
      if (mounted && generation == _generation) {
        state = state.copyWith(
          loading: false,
          refreshing: false,
          error: error.toString(),
        );
      }
    }
  }

  Future<void> loadMore() async {
    if (!mounted ||
        state.loading ||
        state.refreshing ||
        state.loadingMore ||
        !state.hasMore) {
      return;
    }
    final generation = _generation, requested = state.page + 1;
    state = state.copyWith(loadingMore: true, error: null);
    try {
      final page = await fetch(requested);
      if (!mounted || generation != _generation) return;
      if (page.page != requested) {
        throw const FormatException('Unexpected listing page');
      }
      state = state.copyWith(
        items: _merge(state.items, page.items),
        page: page.page,
        lastPage: page.lastPage,
        loadingMore: false,
        error: null,
      );
    } catch (error) {
      if (mounted && generation == _generation) {
        state = state.copyWith(loadingMore: false, error: error.toString());
      }
    }
  }

  List<T> _merge(List<T> old, List<T> incoming) => List.unmodifiable(
    {
      for (final item in old) idOf(item): item,
      for (final item in incoming) idOf(item): item,
    }.values,
  );

  Future<void> delete(String id) => _mutate(id, () async {
    await deleteListing(id);
    if (mounted) remove(id);
  });

  Future<void> changeAvailability(String id, bool value) => _mutate(
    id,
    () async {
      final updated = await updateAvailability(id, value);
      if (!mounted) return;
      if (idOf(updated) != id) {
        throw const FormatException('Unexpected listing update');
      }
      // Retire reads started before this write, including a pending next page.
      _generation++;
      final items = [
        for (final item in state.items)
          if (idOf(item) != id || accept?.call(updated) != false)
            idOf(item) == id ? updated : item,
      ];
      state = state.copyWith(
        items: List.unmodifiable(items),
        page: 0,
        lastPage: 1,
        loadingMore: false,
        loading: false,
        refreshing: false,
      );
    },
  );

  Future<void> _mutate(String id, Future<void> Function() operation) async {
    if (!mounted ||
        state.busyIds.contains(id) ||
        !state.items.any((item) => idOf(item) == id)) {
      return;
    }
    state = state.copyWith(busyIds: {...state.busyIds, id});
    try {
      await operation();
      if (mounted) {
        onChanged?.call();
        await refresh();
      }
    } finally {
      if (mounted) {
        state = state.copyWith(busyIds: {...state.busyIds}..remove(id));
      }
    }
  }

  void remove(String id) {
    if (!mounted) return;
    _generation++;
    state = state.copyWith(
      items: List.unmodifiable(state.items.where((p) => idOf(p) != id)),
      page: 0,
      lastPage: 1,
      loading: false,
      refreshing: false,
      loadingMore: false,
    );
  }
}
