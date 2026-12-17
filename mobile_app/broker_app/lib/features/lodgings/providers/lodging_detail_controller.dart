import 'dart:async';

import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter/material.dart' show DateTimeRange, DateUtils;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/lodging_inventory.dart';
import '../repositories/lodging_repository.dart';
import 'lodging_list_provider.dart';

class LodgingDetailState {
  const LodgingDetailState({
    required this.dates,
    this.lodging,
    this.loading = false,
    this.error,
    this.inventory,
    this.inventoryLoading = false,
    this.inventoryError,
  });

  /// The last listing received, kept while a refresh runs or fails.
  final Lodging? lodging;
  final bool loading;
  final Object? error;

  /// The stay the room availability below refers to.
  final DateTimeRange dates;
  final LodgingInventory? inventory;
  final bool inventoryLoading;
  final String? inventoryError;

  LodgingDetailState copyWith({
    Lodging? lodging,
    bool? loading,
    Object? Function()? error,
    DateTimeRange? dates,
    LodgingInventory? Function()? inventory,
    bool? inventoryLoading,
    String? Function()? inventoryError,
  }) => LodgingDetailState(
    lodging: lodging ?? this.lodging,
    loading: loading ?? this.loading,
    error: error == null ? this.error : error(),
    dates: dates ?? this.dates,
    inventory: inventory == null ? this.inventory : inventory(),
    inventoryLoading: inventoryLoading ?? this.inventoryLoading,
    inventoryError: inventoryError == null
        ? this.inventoryError
        : inventoryError(),
  );
}

/// The stay to check first: the dates searched for when they are still
/// valid, otherwise tonight.
DateTimeRange initialStayDates(
  DateTime? checkIn,
  DateTime? checkOut,
  DateTime now,
) {
  final today = DateUtils.dateOnly(now);
  final start = checkIn != null && !checkIn.isBefore(today) ? checkIn : today;
  return DateTimeRange(
    start: start,
    end: checkOut != null && checkOut.isAfter(start)
        ? checkOut
        : start.add(const Duration(days: 1)),
  );
}

/// Loads one lodging and the rooms free for the chosen stay, and runs the
/// host's availability command and guests' ratings. Polling, dialogs and
/// navigation stay in the screen.
class LodgingDetailController extends StateNotifier<LodgingDetailState> {
  LodgingDetailController(
    this.lodgingId,
    this._repository, {
    required DateTimeRange dates,
    Lodging? initial,
  }) : super(LodgingDetailState(dates: dates, lodging: initial, loading: true));

  final String lodgingId;
  final LodgingRepository _repository;
  int _generation = 0;
  int _inventoryGeneration = 0;

  Future<void> load() async {
    if (!mounted) return;
    final generation = ++_generation;
    state = state.copyWith(loading: true, error: () => null);
    try {
      final lodging = await _repository.fetchLodgingDetail(lodgingId);
      if (!mounted || generation != _generation) return;
      state = state.copyWith(lodging: lodging, loading: false);
      unawaited(loadInventory());
    } catch (error) {
      if (!mounted || generation != _generation) return;
      state = state.copyWith(error: () => error, loading: false);
    }
  }

  /// Checks [dates] (default: the current stay) and makes them the stay the
  /// page shows. Returns the result, or null when the check failed or a
  /// newer one replaced it.
  Future<LodgingInventory?> loadInventory([DateTimeRange? dates]) async {
    if (!mounted) return null;
    final generation = ++_inventoryGeneration;
    final stay = dates ?? state.dates;
    state = state.copyWith(
      dates: stay,
      inventory: () => null,
      inventoryLoading: true,
      inventoryError: () => null,
    );
    try {
      final inventory = await _repository.fetchInventory(
        lodgingId,
        stay.start,
        stay.end,
      );
      if (!mounted || generation != _inventoryGeneration) return null;
      state = state.copyWith(
        inventory: () => inventory,
        inventoryLoading: false,
      );
      return inventory;
    } catch (error) {
      if (!mounted || generation != _inventoryGeneration) return null;
      state = state.copyWith(
        inventoryLoading: false,
        inventoryError: () => ApiErrorHandler.getErrorMessage(error),
      );
      return null;
    }
  }

  /// Free rooms of one type for [dates], without changing the page's stay.
  Future<int?> roomAvailability(String roomId, DateTimeRange dates) =>
      _repository.fetchAvailability(
        lodgingId,
        dates.start,
        dates.end,
        roomId: roomId,
      );

  /// Opens or closes the listing for booking. The server's copy replaces
  /// the page and supersedes any load still in flight.
  Future<void> setAvailability(bool available) async {
    final updated = await _repository.updateLodging(lodgingId, {
      'is_available': available,
    });
    if (!mounted) return;
    _generation++;
    state = state.copyWith(lodging: updated, loading: false, error: () => null);
  }

  /// Submits a rating, then reloads so the new average shows.
  Future<void> rate(int rating, String review) async {
    await _repository.rateLodging(lodgingId, rating, review);
    unawaited(load());
  }
}

typedef LodgingDetailKey = ({String id, Lodging? initial});

final lodgingDetailProvider = StateNotifierProvider.autoDispose
    .family<LodgingDetailController, LodgingDetailState, LodgingDetailKey>((
      ref,
      key,
    ) {
      ref.watch(authStateProvider.select((state) => state.user?.id));
      final browse = ref.read(lodgingListProvider);
      final controller = LodgingDetailController(
        key.id,
        ref.watch(lodgingRepositoryProvider),
        initial: key.initial,
        dates: initialStayDates(
          browse.checkIn,
          browse.checkOut,
          DateTime.now(),
        ),
      );
      controller.load();
      return controller;
    });
