import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/saved_listing.dart';
import '../repositories/saved_listings_repository.dart';

class SavedListingState {
  const SavedListingState({this.saved, this.busy = false});
  final bool? saved;
  final bool busy;
}

class SavedListingController extends StateNotifier<SavedListingState> {
  SavedListingController(this._repository, this.listing, {this.onSaved})
    : super(const SavedListingState());
  final SavedListingsRepository _repository;
  final SavedListingKey listing;
  final void Function(bool saved)? onSaved;

  Future<bool> toggle(bool initial) async {
    if (state.busy) return state.saved ?? initial;
    final previous = state.saved ?? initial;
    state = SavedListingState(saved: previous, busy: true);
    try {
      await _repository.setSaved(listing, saved: !previous);
    } catch (_) {
      if (mounted) state = SavedListingState(saved: previous);
      rethrow;
    }
    if (mounted) {
      state = SavedListingState(saved: !previous);
      onSaved?.call(!previous);
    }
    return !previous;
  }
}

class SavedListingsState {
  const SavedListingsState({
    this.kind = 'properties',
    this.page = 1,
    this.result = const AsyncLoading(),
  });
  final String kind;
  final int page;
  final AsyncValue<SavedListingsPage> result;
}

class SavedListingsController extends StateNotifier<SavedListingsState> {
  SavedListingsController(this._repository) : super(const SavedListingsState());
  final SavedListingsRepository _repository;
  int _generation = 0;

  /// Reloads the current page, keeping it on screen until the answer.
  Future<void> refresh() => load(keep: true);

  Future<void> load({String? kind, int? page, bool keep = false}) async {
    final generation = ++_generation;
    final nextKind = kind ?? state.kind;
    final nextPage = page ?? (nextKind != state.kind ? 1 : state.page);
    final shown = keep ? state.result : const AsyncLoading<SavedListingsPage>();
    state = SavedListingsState(kind: nextKind, page: nextPage, result: shown);
    try {
      final result = await _repository.fetchPage(
        kind: nextKind,
        page: nextPage,
      );
      if (!mounted || generation != _generation) return;
      state = SavedListingsState(
        kind: nextKind,
        page: nextPage,
        result: AsyncData(result),
      );
    } catch (error, stackTrace) {
      if (!mounted || generation != _generation || shown.hasValue) return;
      state = SavedListingsState(
        kind: nextKind,
        page: nextPage,
        result: AsyncError(error, stackTrace),
      );
    }
  }
}
