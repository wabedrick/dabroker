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
    this.savedLocked = false,
  });
  final List<Booking> items;
  final bool loading, refreshing, loadingMore, failed;
  final int page, lastPage;

  /// Set while [items] are copies kept on this phone, not a server answer.
  final DateTime? savedAt;

  /// The server did not answer and this phone holds copies it may not show yet.
  final bool savedLocked;
  bool get hasMore => page > 0 && page < lastPage;
}

class BookingListNotifier extends StateNotifier<BookingListState> {
  BookingListNotifier(
    this.repository,
    this.host, {
    this.enabled = true,
    this.saved,
    bool unlocked = false,
  }) : _unlocked = unlocked,
       super(const BookingListState()) {
    refresh();
  }
  final BookingRepository repository;
  final bool host, enabled;

  /// Copies that may be shown, once unlocked, until the server answers.
  /// Null for hosts' reservations.
  final SavedBookings? saved;
  bool _unlocked;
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
    if (!more && state.items.isEmpty && _unlocked) {
      unawaited(_showSaved(generation));
    }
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
      if (!refused && !more && state.items.isEmpty) {
        await _showSaved(generation);
      }
    }
  }

  /// Fills an empty list from this phone. Once unlocked this also happens while
  /// the server is asked, so that a weak connection does not hide a trip until
  /// the request times out.
  Future<void> _showSaved(int generation) async {
    final copies = await saved?.all() ?? const [];
    if (!mounted ||
        generation != _generation ||
        state.items.isNotEmpty ||
        state.page > 0 ||
        copies.isEmpty) {
      return;
    }
    final waiting = state.loading || state.refreshing;
    if (!_unlocked) {
      if (!waiting) _hideSaved();
      return;
    }
    state = BookingListState(
      items: List.unmodifiable(copies.map((copy) => copy.booking)),
      loading: false,
      refreshing: waiting,
      failed: state.failed,
      savedAt: copies
          .map((copy) => copy.savedAt)
          .reduce((a, b) => a.isBefore(b) ? a : b),
    );
  }

  void _hideSaved() => state = BookingListState(
    loading: state.loading || state.refreshing,
    failed: state.failed,
    savedLocked: true,
  );

  /// Follows the phone owner's confirmation. Server answers are unaffected.
  void setUnlocked(bool unlocked) {
    if (!mounted) return;
    _unlocked = unlocked;
    if (unlocked) {
      if (state.items.isEmpty) unawaited(_showSaved(_generation));
    } else if (state.savedAt != null) {
      _hideSaved();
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
      savedAt: state.savedAt,
    );
    refresh();
  }
}
