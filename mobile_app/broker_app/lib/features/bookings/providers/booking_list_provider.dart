import 'package:broker_app/data/models/booking.dart';
import 'package:broker_app/features/bookings/repositories/booking_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class BookingListState {
  const BookingListState({
    this.items = const [],
    this.loading = true,
    this.refreshing = false,
    this.loadingMore = false,
    this.failed = false,
    this.page = 0,
    this.lastPage = 1,
  });
  final List<Booking> items;
  final bool loading, refreshing, loadingMore, failed;
  final int page, lastPage;
  bool get hasMore => page > 0 && page < lastPage;
}

class BookingListNotifier extends StateNotifier<BookingListState> {
  BookingListNotifier(this.repository, this.host, {this.enabled = true})
    : super(const BookingListState()) {
    refresh();
  }
  final BookingRepository repository;
  final bool host, enabled;
  int _generation = 0;
  Future<void> refresh() => _load(false);
  Future<void> loadMore() => _load(true);
  Future<void> _load(bool more) async {
    if (!mounted ||
        (more && (!state.hasMore || state.refreshing || state.loadingMore))) {
      return;
    }
    if (!enabled) {
      state = const BookingListState(loading: false);
      return;
    }
    final generation = more ? _generation : ++_generation;
    final requested = more ? state.page + 1 : 1;
    state = BookingListState(
      items: state.items,
      loading: !more && state.items.isEmpty,
      refreshing: !more && state.items.isNotEmpty,
      loadingMore: more,
      page: more ? state.page : 0,
      lastPage: more ? state.lastPage : 1,
    );
    try {
      final result = await repository.getPage(host: host, page: requested);
      if (!mounted || generation != _generation) return;
      if (result.page != requested) {
        throw const FormatException('Unexpected booking page');
      }
      final items = {
        if (more)
          for (final item in state.items) item.publicId: item,
        for (final item in result.items) item.publicId: item,
      };
      state = BookingListState(
        items: List.unmodifiable(items.values),
        loading: false,
        page: result.page,
        lastPage: result.lastPage,
      );
    } catch (_) {
      if (!mounted || generation != _generation) return;
      state = BookingListState(
        items: state.items,
        loading: false,
        failed: true,
        page: more ? state.page : 0,
        lastPage: more ? state.lastPage : 1,
      );
    }
  }

  void replace(Booking booking) {
    if (!mounted) return;
    ++_generation;
    state = BookingListState(
      items: List.unmodifiable(
        state.items.map(
          (item) => item.publicId == booking.publicId ? booking : item,
        ),
      ),
      loading: false,
    );
    refresh();
  }
}
