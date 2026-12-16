import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/owner_statistics.dart';
import '../models/subscription.dart';
import '../repositories/owner_statistics_repository.dart';

class OwnerStatisticsState {
  const OwnerStatisticsState({
    this.days = 30,
    this.page = 1,
    this.result = const AsyncLoading(),
  });
  final int days;
  final int page;
  final AsyncValue<OwnerStatisticsPage> result;
}

class OwnerStatisticsController extends StateNotifier<OwnerStatisticsState> {
  OwnerStatisticsController(this._repository, this.scope)
    : super(const OwnerStatisticsState());
  final OwnerStatisticsRepository _repository;
  final SubscriptionScope scope;
  int _generation = 0;

  Future<void> load({int? days, int? page}) async {
    if (!mounted) return;
    final nextDays = days ?? state.days;
    final nextPage = nextDays != state.days ? 1 : page ?? state.page;
    if (!ownerStatisticsRanges.contains(nextDays) || nextPage < 1) return;
    final generation = ++_generation;
    state = OwnerStatisticsState(days: nextDays, page: nextPage);
    try {
      final result = await _repository.fetch(
        scope,
        days: nextDays,
        page: nextPage,
      );
      if (!mounted || generation != _generation) return;
      state = OwnerStatisticsState(
        days: nextDays,
        page: result.page,
        result: AsyncData(result),
      );
    } catch (error, stack) {
      if (!mounted || generation != _generation) return;
      state = OwnerStatisticsState(
        days: nextDays,
        page: nextPage,
        result: AsyncError(error, stack),
      );
    }
  }
}
