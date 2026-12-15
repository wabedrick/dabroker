import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/listing_organization.dart';
import '../models/subscription.dart';
import '../repositories/subscription_repository.dart';

class SubscriptionsState {
  const SubscriptionsState({
    this.organization,
    this.page = 1,
    this.result = const AsyncLoading(),
    this.busy = false,
    this.commandError,
  });
  final ListingOrganization? organization;
  final int page;
  final AsyncValue<SubscriptionSnapshot> result;
  final bool busy;
  final String? commandError;
}

class SubscriptionsController extends StateNotifier<SubscriptionsState> {
  SubscriptionsController(
    this._repository, {
    required this.country,
    ListingOrganization? organization,
    this.onPlanChanged,
  }) : super(SubscriptionsState(organization: organization));
  final SubscriptionRepository _repository;
  final String country;
  final void Function()? onPlanChanged;
  String? _lastPlanId;
  int _generation = 0;
  SubscriptionScope get scope =>
      (country: country, organization: state.organization?.id);

  Future<void> load({int? page}) async {
    if (!mounted || state.busy) return;
    await _load(page: page);
  }

  Future<void> chooseAccount(ListingOrganization? organization) async {
    if (!mounted || state.busy) return;
    state = SubscriptionsState(organization: organization);
    await _load(page: 1);
  }

  Future<void> _load({int? page, bool busy = false}) async {
    final nextPage = page ?? state.page;
    if (nextPage < 1) return;
    final generation = ++_generation;
    final organization = state.organization;
    final requestScope = scope;
    state = SubscriptionsState(
      organization: organization,
      page: nextPage,
      busy: busy,
    );
    try {
      final (overview, history) = await (
        _repository.overview(requestScope),
        _repository.history(requestScope, page: nextPage),
      ).wait;
      if (!mounted || generation != _generation) return;
      state = SubscriptionsState(
        organization: organization,
        page: nextPage,
        result: AsyncData(
          SubscriptionSnapshot(overview: overview, history: history),
        ),
      );
      final id = overview.plan?.id;
      if (id != _lastPlanId) {
        _lastPlanId = id;
        onPlanChanged?.call();
      }
    } catch (error, stack) {
      if (!mounted || generation != _generation) return;
      state = SubscriptionsState(
        organization: organization,
        page: nextPage,
        result: AsyncError(error, stack),
      );
    }
  }

  bool canCancel(String id) =>
      mounted &&
      !state.busy &&
      (state.result.asData?.value.history.entries.any(
            (entry) => entry.id == id && entry.supportsCancellation,
          ) ??
          false);

  Future<bool> cancel(String id) async {
    if (!canCancel(id)) return false;
    final previous = state;
    state = SubscriptionsState(
      organization: previous.organization,
      page: previous.page,
      result: previous.result,
      busy: true,
    );
    try {
      await _repository.cancel(id);
    } catch (error) {
      if (!mounted) return false;
      state = SubscriptionsState(
        organization: previous.organization,
        page: previous.page,
        result: previous.result,
        commandError: error is SubscriptionFailure
            ? error.message
            : 'Could not cancel. Retry.',
      );
      return false;
    }
    if (!mounted) return false;
    await _load(busy: true);
    return mounted;
  }
}

class ListingSelectionState {
  ListingSelectionState({
    this.result = const AsyncLoading(),
    Iterable<String> selected = const [],
    this.busy = false,
    this.saved = false,
    this.commandError,
  }) : selected = Set.unmodifiable(selected);
  final AsyncValue<SubscriptionListingOptions> result;
  final Set<String> selected;
  final bool busy;
  final bool saved;
  final String? commandError;
  bool get canSave {
    final options = result.asData?.value;
    return !busy &&
        !saved &&
        options != null &&
        options.limit != null &&
        options.listings.isNotEmpty &&
        selected.length <= options.limit!;
  }
}

class ListingSelectionController extends StateNotifier<ListingSelectionState> {
  ListingSelectionController(this._repository, this.scope, {this.onSaved})
    : super(ListingSelectionState());
  final SubscriptionRepository _repository;
  final SubscriptionScope scope;
  final void Function()? onSaved;
  int _generation = 0;

  Future<void> load() async {
    if (!mounted || state.busy || state.saved) return;
    final generation = ++_generation;
    state = ListingSelectionState();
    try {
      final options = await _repository.listingOptions(scope);
      if (!mounted || generation != _generation) return;
      state = ListingSelectionState(
        result: AsyncData(options),
        selected: options.listings
            .where((item) => item.available)
            .map((item) => item.id),
      );
    } catch (error, stack) {
      if (!mounted || generation != _generation) return;
      state = ListingSelectionState(result: AsyncError(error, stack));
    }
  }

  void select(String id, bool selected) {
    if (!mounted ||
        state.busy ||
        state.saved ||
        !(state.result.asData?.value.listings.any((item) => item.id == id) ??
            false)) {
      return;
    }
    final ids = {...state.selected};
    if (selected) {
      ids.add(id);
    } else {
      ids.remove(id);
    }
    state = ListingSelectionState(result: state.result, selected: ids);
  }

  Future<bool> save() async {
    if (!mounted || !state.canSave) return false;
    final previous = state;
    state = ListingSelectionState(
      result: previous.result,
      selected: previous.selected,
      busy: true,
    );
    try {
      await _repository.selectListings(
        scope,
        List.unmodifiable(previous.selected),
      );
    } catch (error) {
      if (!mounted) return false;
      state = ListingSelectionState(
        result: previous.result,
        selected: previous.selected,
        commandError: error is SubscriptionFailure
            ? error.message
            : 'Could not save selection. Retry.',
      );
      return false;
    }
    if (!mounted) return false;
    state = ListingSelectionState(
      result: previous.result,
      selected: previous.selected,
      saved: true,
    );
    onSaved?.call();
    return true;
  }
}
