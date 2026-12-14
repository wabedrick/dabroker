import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/billing.dart';
import '../repositories/billing_repository.dart';

class BillingHistoryState {
  const BillingHistoryState({
    this.page = 1,
    this.result = const AsyncLoading(),
  });
  final int page;
  final AsyncValue<BillingPage> result;
}

class BillingHistoryController extends StateNotifier<BillingHistoryState> {
  BillingHistoryController(this._repository)
    : super(const BillingHistoryState());

  final BillingRepository _repository;
  int _generation = 0;

  Future<void> load({int? page}) async {
    if (!mounted) return;
    final nextPage = page ?? state.page;
    if (nextPage < 1) return;
    final generation = ++_generation;
    state = BillingHistoryState(page: nextPage);
    try {
      final result = await _repository.history(page: nextPage);
      if (!mounted || generation != _generation) return;
      state = BillingHistoryState(page: nextPage, result: AsyncData(result));
    } catch (error, stack) {
      if (!mounted || generation != _generation) return;
      state = BillingHistoryState(
        page: nextPage,
        result: AsyncError(error, stack),
      );
    }
  }
}

class BillingReceiptState {
  const BillingReceiptState({
    this.result = const AsyncLoading(),
    this.busy = false,
    this.commandError,
  });
  final AsyncValue<BillingReceipt> result;
  final bool busy;
  final String? commandError;
}

class BillingReceiptController extends StateNotifier<BillingReceiptState> {
  BillingReceiptController(
    this._repository,
    this.id, {
    required this.allowDevelopmentCancellation,
  }) : super(const BillingReceiptState());

  final BillingRepository _repository;
  final String id;
  final bool allowDevelopmentCancellation;
  int _generation = 0;

  bool get showCancellation =>
      mounted &&
      allowDevelopmentCancellation &&
      state.result.asData?.value.supportsCancellation == true;

  bool get canCancel => showCancellation && !state.busy;

  Future<void> load() async {
    if (!mounted || state.busy) return;
    await _load();
  }

  Future<void> _load({bool busy = false}) async {
    final generation = ++_generation;
    state = BillingReceiptState(busy: busy);
    try {
      final result = await _repository.receipt(id);
      if (!mounted || generation != _generation) return;
      state = BillingReceiptState(result: AsyncData(result));
    } catch (error, stack) {
      if (!mounted || generation != _generation) return;
      state = BillingReceiptState(result: AsyncError(error, stack));
    }
  }

  /// The caller confirms intent; this controller enforces eligibility and
  /// duplicate suppression. Only a subsequent server read confirms status.
  Future<bool> cancel() async {
    if (!canCancel) return false;
    final previous = state.result;
    state = BillingReceiptState(result: previous, busy: true);
    try {
      await _repository.cancel(id);
    } catch (error) {
      if (!mounted) return false;
      state = BillingReceiptState(
        result: previous,
        commandError: error is BillingFailure
            ? error.message
            : 'Could not cancel checkout. Refresh and retry.',
      );
      return false;
    }
    if (!mounted) return false;
    await _load(busy: true);
    return mounted;
  }
}
