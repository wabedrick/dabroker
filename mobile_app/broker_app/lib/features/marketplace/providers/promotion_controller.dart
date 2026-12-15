import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/promotion.dart';
import '../repositories/promotion_repository.dart';

class BoostState {
  const BoostState({
    this.catalog = const AsyncLoading(),
    this.history = const AsyncLoading(),
    this.start,
    this.busy = false,
    this.reserved = false,
    this.commandError,
  });
  final AsyncValue<PromotionCatalog> catalog;
  final AsyncValue<PromotionPage> history;
  final DateTime? start;
  final bool busy;
  final bool reserved;
  final String? commandError;

  BoostState copyWith({
    AsyncValue<PromotionCatalog>? catalog,
    AsyncValue<PromotionPage>? history,
    DateTime? start,
    bool clearStart = false,
    bool? busy,
    bool? reserved,
    String? error,
  }) => BoostState(
    catalog: catalog ?? this.catalog,
    history: history ?? this.history,
    start: clearStart ? null : start ?? this.start,
    busy: busy ?? this.busy,
    reserved: reserved ?? this.reserved,
    commandError: error,
  );
}

class PropertyBoostController extends StateNotifier<BoostState> {
  PropertyBoostController(
    this._repository,
    this.propertyId, {
    required this.newKey,
    required this.now,
    this.onReserved,
  }) : _key = newKey(),
       super(const BoostState());
  final PromotionRepository _repository;
  final String propertyId;
  final String Function() newKey;
  final DateTime Function() now;
  final void Function()? onReserved;
  String _key;
  int _catalogGeneration = 0, _historyGeneration = 0;

  bool get canReserve =>
      mounted &&
      !state.busy &&
      !state.reserved &&
      state.catalog.valueOrNull?.boost.canReserve == true;

  Future<void> loadCatalog() async {
    if (!mounted) return;
    final generation = ++_catalogGeneration;
    state = state.copyWith(
      catalog: const AsyncLoading<PromotionCatalog>().copyWithPrevious(
        state.catalog,
      ),
    );
    try {
      final result = await _repository.catalog(propertyId);
      if (!mounted || generation != _catalogGeneration) return;
      state = state.copyWith(catalog: AsyncData(result));
    } catch (error, stack) {
      if (!mounted || generation != _catalogGeneration) return;
      state = state.copyWith(catalog: AsyncError(error, stack));
    }
  }

  Future<void> loadHistory({bool more = false}) async {
    if (!mounted || (more && state.history.isLoading)) return;
    final previous = state.history.valueOrNull;
    if (more && (previous == null || previous.page >= previous.lastPage)) {
      return;
    }
    final next = more ? previous!.page + 1 : 1;
    final generation = ++_historyGeneration;
    state = state.copyWith(
      history: const AsyncLoading<PromotionPage>().copyWithPrevious(
        state.history,
      ),
    );
    try {
      final result = await _repository.history(propertyId, page: next);
      if (!mounted || generation != _historyGeneration) return;
      final items = <String, PromotionCampaign>{
        if (more)
          for (final item in previous!.items) item.id: item,
      };
      for (final item in result.items) {
        items.putIfAbsent(item.id, () => item);
      }
      state = state.copyWith(
        history: AsyncData(
          PromotionPage(
            items: items.values,
            page: next,
            lastPage: result.lastPage,
          ),
        ),
      );
    } catch (error, stack) {
      if (!mounted || generation != _historyGeneration) return;
      state = state.copyWith(
        history: AsyncError<PromotionPage>(error, stack).copyWithPrevious(
          previous == null ? const AsyncLoading() : AsyncData(previous),
        ),
      );
    }
  }

  bool chooseStart(DateTime? start) {
    if (!mounted || state.busy) return false;
    if (start != null &&
        !(state.catalog.valueOrNull?.boost.allowsStart(start, now()) ??
            false)) {
      return false;
    }
    _key = newKey();
    state = state.copyWith(
      start: start,
      clearStart: start == null,
      reserved: false,
    );
    return true;
  }

  Future<bool> reserve() async {
    if (!canReserve) return false;
    final key = _key;
    final start = state.start;
    state = state.copyWith(busy: true);
    try {
      await _repository.reserve(propertyId, key: key, start: start);
    } catch (error) {
      if (!mounted) return false;
      state = state.copyWith(
        busy: false,
        error: error is PromotionFailure
            ? error.message
            : 'Could not reserve the boost. Please try again.',
      );
      return false;
    }
    if (!mounted) return false;
    state = state.copyWith(busy: false, reserved: true);
    onReserved?.call();
    // A failed refresh must not turn a confirmed reservation into another write.
    unawaited(loadCatalog());
    unawaited(loadHistory());
    return true;
  }
}

class PromotionPackagesState {
  const PromotionPackagesState({
    this.catalog = const AsyncLoading(),
    this.start,
    this.busy = false,
    this.commandError,
  });
  final AsyncValue<PromotionCatalog> catalog;
  final DateTime? start;
  final bool busy;
  final String? commandError;
  PromotionPackagesState copyWith({
    AsyncValue<PromotionCatalog>? catalog,
    DateTime? start,
    bool clearStart = false,
    bool? busy,
    String? error,
  }) => PromotionPackagesState(
    catalog: catalog ?? this.catalog,
    start: clearStart ? null : start ?? this.start,
    busy: busy ?? this.busy,
    commandError: error,
  );
}

class PromotionPackagesController
    extends StateNotifier<PromotionPackagesState> {
  PromotionPackagesController(
    this._repository,
    this.propertyId, {
    required this.newKey,
    required this.now,
    required this.allowSandboxCheckout,
  }) : super(const PromotionPackagesState());
  final PromotionRepository _repository;
  final String propertyId;
  final String Function() newKey;
  final DateTime Function() now;
  final bool allowSandboxCheckout;
  final _keys = <({String package, String? start}), String>{};
  int _generation = 0;

  bool get checkoutAvailable =>
      mounted &&
      allowSandboxCheckout &&
      state.catalog.asData?.value.sandboxCheckoutAvailable == true;

  Future<void> load() async {
    if (!mounted || state.busy) return;
    final generation = ++_generation;
    state = state.copyWith(catalog: const AsyncLoading());
    try {
      final result = await _repository.catalog(propertyId);
      if (!mounted || generation != _generation) return;
      state = state.copyWith(catalog: AsyncData(result));
    } catch (error, stack) {
      if (!mounted || generation != _generation) return;
      state = state.copyWith(catalog: AsyncError(error, stack));
    }
  }

  bool chooseStart(DateTime? start) {
    if (!mounted || state.busy || !checkoutAvailable) return false;
    final current = now();
    if (start != null &&
        (start.isBefore(current) ||
            start.isAfter(packageScheduleEnd(current)))) {
      return false;
    }
    state = state.copyWith(start: start, clearStart: start == null);
    return true;
  }

  Future<bool> checkout(String package) async {
    if (!mounted ||
        state.busy ||
        !checkoutAvailable ||
        !(state.catalog.asData?.value.packages.any(
              (offer) => offer.code == package,
            ) ??
            false)) {
      return false;
    }
    final start = state.start;
    final selection = (
      package: package,
      start: start?.toUtc().toIso8601String(),
    );
    final key = _keys.putIfAbsent(selection, newKey);
    state = state.copyWith(busy: true);
    try {
      await _repository.checkout(
        propertyId,
        package: package,
        key: key,
        start: start,
      );
    } catch (error) {
      if (!mounted) return false;
      state = state.copyWith(
        busy: false,
        error: error is PromotionFailure
            ? error.message
            : 'Could not prepare promotion. Retry with the same selection.',
      );
      return false;
    }
    // Keep the key after success: reopening the same selection resolves the
    // same checkout, rather than accidentally creating another payment.
    return mounted;
  }

  void finishCheckout() {
    if (mounted && state.busy) state = state.copyWith(busy: false);
  }
}
