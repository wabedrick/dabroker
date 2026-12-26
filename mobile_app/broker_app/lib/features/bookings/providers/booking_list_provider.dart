import 'dart:async';

import 'package:broker_app/core/errors/request_failure.dart';
import 'package:broker_app/data/models/booking.dart';
import 'package:broker_app/features/bookings/repositories/booking_repository.dart';
import 'package:broker_app/features/bookings/repositories/saved_bookings.dart';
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
    this.savedAt,
  });
  final List<Booking> items;
  final bool loading, refreshing, loadingMore, failed;
  final int page, lastPage;

  /// Set while [items] are copies kept on this phone, not a server answer.
  final DateTime? savedAt;
  bool get hasMore => page > 0 && page < lastPage;
}

class BookingListNotifier extends StateNotifier<BookingListState> {
  BookingListNotifier(
    this.repository,
    this.host, {
    this.enabled = true,
    this.saved,
  }) : super(const BookingListState()) {
    refresh();
  }
  final BookingRepository repository;
  final bool host, enabled;

  /// Copies shown until the server answers. Null for hosts' reservations.
  final SavedBookings? saved;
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
      savedAt: state.savedAt,
    );
    final copies = !more && state.items.isEmpty ? _showSaved(generation) : null;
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
      unawaited(
        saved?.save(
          result.items,
          complete: result.page == 1 && result.lastPage <= 1,
        ),
      );
    } catch (error) {
      if (copies != null) await copies;
      if (!mounted || generation != _generation) return;
      // Saved copies stand in for a missing answer, never for a refusal.
      final refused =
          error is RequestFailure &&
          (error.statusCode == 401 || error.statusCode == 403);
      final hide = refused && state.savedAt != null;
      state = BookingListState(
        items: hide ? const [] : state.items,
        loading: false,
        failed: true,
        page: more ? state.page : 0,
        lastPage: more ? state.lastPage : 1,
        savedAt: hide ? null : state.savedAt,
      );
    }
  }

  /// Fills an empty list while the server is asked, so that a weak connection
  /// does not hide a trip until the request times out.
  Future<void>? _showSaved(int generation) => saved?.all().then((copies) {
    if (!mounted ||
        generation != _generation ||
        !state.loading ||
        copies.isEmpty) {
      return;
    }
    state = BookingListState(
      items: List.unmodifiable(copies.map((copy) => copy.booking)),
      loading: false,
      refreshing: true,
      savedAt: copies
          .map((copy) => copy.savedAt)
          .reduce((a, b) => a.isBefore(b) ? a : b),
    );
  });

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
      savedAt: state.savedAt,
    );
    refresh();
  }
}
