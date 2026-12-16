import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/admin_review_repository.dart';
import '../models/admin_review.dart';

typedef AdminReviewScope = ({
  bool deletions,
  String? propertyId,
  String? lodgingId,
});

class AdminReviewState {
  AdminReviewState({
    this.status = 'pending',
    this.kind = 'identity',
    this.page = 1,
    this.result = const AsyncLoading(),
    this.busyItem,
    Map<String, String> itemErrors = const {},
  }) : itemErrors = Map.unmodifiable(itemErrors);
  final String status;
  final String kind;
  final int page;
  final AsyncValue<AdminReviewPage> result;

  /// The item whose decision or evidence request is in flight.
  final String? busyItem;
  final Map<String, String> itemErrors;

  bool get busy => busyItem != null;

  AdminReviewState copyWith({
    String? status,
    String? kind,
    int? page,
    AsyncValue<AdminReviewPage>? result,
    String? Function()? busyItem,
    Map<String, String>? itemErrors,
  }) => AdminReviewState(
    status: status ?? this.status,
    kind: kind ?? this.kind,
    page: page ?? this.page,
    result: result ?? this.result,
    busyItem: busyItem == null ? this.busyItem : busyItem(),
    itemErrors: itemErrors ?? this.itemErrors,
  );
}

class AdminReviewController extends StateNotifier<AdminReviewState> {
  AdminReviewController(this._repository, this.scope, {this.onChanged})
    : super(AdminReviewState());
  final AdminReviewRepository _repository;
  final AdminReviewScope scope;

  /// Called after a decision changes server state, so dependent views refresh.
  final void Function()? onChanged;
  int _generation = 0;

  AdminReviewQuery get query => (
    deletions: scope.deletions,
    status: state.status,
    kind: state.kind,
    page: state.page,
    propertyId: scope.propertyId,
    lodgingId: scope.lodgingId,
  );

  List<String> get statusFilters =>
      scope.deletions ? deletionStatusFilters : verificationStatusFilters;

  Future<void> load({String? status, String? kind, int? page}) async {
    if (!mounted) return;
    if (status != null && !statusFilters.contains(status)) return;
    if (kind != null && !verificationKindFilters.contains(kind)) return;
    final filtersChanged =
        (status != null && status != state.status) ||
        (kind != null && kind != state.kind);
    final nextPage = filtersChanged ? 1 : page ?? state.page;
    if (nextPage < 1) return;
    final generation = ++_generation;
    state = state.copyWith(
      status: status,
      kind: kind,
      page: nextPage,
      result: const AsyncLoading(),
      itemErrors: const {},
    );
    final request = query;
    try {
      final result = await _repository.fetch(request);
      if (!mounted || generation != _generation) return;
      state = state.copyWith(result: AsyncData(result));
    } catch (error, stack) {
      if (!mounted || generation != _generation) return;
      state = state.copyWith(result: AsyncError(error, stack));
    }
  }

  Future<bool> decide(
    AdminReviewItem item,
    String status, {
    String reason = '',
    bool locationConfirmed = false,
  }) async {
    if (!mounted || state.busy) return false;
    _start(item);
    try {
      await _repository.decide(
        item,
        deletion: scope.deletions,
        status: status,
        reason: reason,
        locationConfirmed: locationConfirmed,
      );
      if (!mounted) return false;
      state = state.copyWith(busyItem: () => null);
      onChanged?.call();
      await load();
      return true;
    } catch (error) {
      _fail(item, error);
      return false;
    }
  }

  Future<EvidenceDocument?> evidence(
    AdminReviewItem item,
    String documentId,
  ) async {
    if (!mounted || state.busy || scope.deletions) return null;
    _start(item);
    try {
      final document = await _repository.evidence(item.id, documentId);
      if (!mounted) return null;
      state = state.copyWith(busyItem: () => null);
      return document;
    } catch (error) {
      _fail(item, error);
      return null;
    }
  }

  /// Refreshes after an in-person verification recorded elsewhere.
  Future<void> recordedElsewhere() async {
    onChanged?.call();
    await load();
  }

  void _start(AdminReviewItem item) {
    state = state.copyWith(
      busyItem: () => item.id,
      itemErrors: {...state.itemErrors}..remove(item.id),
    );
  }

  void _fail(AdminReviewItem item, Object error) {
    if (!mounted) return;
    state = state.copyWith(
      busyItem: () => null,
      itemErrors: {
        ...state.itemErrors,
        item.id: error is AdminReviewFailure
            ? error.message
            : 'Could not complete the request.',
      },
    );
  }
}

typedef Reviewer = ({int? id, bool superAdmin});

class InPersonState {
  const InPersonState({this.busy = false, this.error});
  final bool busy;
  final String? error;
}

class InPersonVerificationController extends StateNotifier<InPersonState> {
  InPersonVerificationController(
    this._repository,
    this.target, {
    required Reviewer Function() currentReviewer,
  }) : _currentReviewer = currentReviewer,
       _reviewer = currentReviewer(),
       super(const InPersonState());
  final AdminReviewRepository _repository;
  final InPersonTarget target;
  final Reviewer Function() _currentReviewer;

  /// The super admin who opened the review. Another account cannot reuse it.
  final Reviewer _reviewer;

  static const accountChanged =
      'Your account changed. Close this review and open it again.';

  bool get _sameReviewer {
    final current = _currentReviewer();
    return current.superAdmin && current.id == _reviewer.id;
  }

  static bool ready({
    required InPersonTarget target,
    required String reason,
    required bool identityConfirmed,
    required bool locationConfirmed,
  }) =>
      identityConfirmed &&
      (!target.lodging || locationConfirmed) &&
      reason.trim().length >= 10;

  Future<bool> verify({
    required String reason,
    required bool identityConfirmed,
    bool locationConfirmed = false,
  }) async {
    if (!mounted || state.busy) return false;
    if (!_sameReviewer) {
      state = const InPersonState(error: accountChanged);
      return false;
    }
    if (!ready(
      target: target,
      reason: reason,
      identityConfirmed: identityConfirmed,
      locationConfirmed: locationConfirmed,
    )) {
      return false;
    }
    state = const InPersonState(busy: true);
    try {
      await _repository.verifyInPerson(
        target,
        reason: reason,
        locationConfirmed: locationConfirmed,
      );
      if (!mounted) return false;
      if (!_sameReviewer) {
        state = const InPersonState(error: accountChanged);
        return false;
      }
      state = const InPersonState();
      return true;
    } catch (error) {
      if (!mounted) return false;
      state = InPersonState(
        error: error is AdminReviewFailure
            ? error.message
            : 'Could not complete the request.',
      );
      return false;
    }
  }
}
