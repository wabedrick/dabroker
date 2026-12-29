import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/admin_repository.dart';
import '../models/content_report.dart';
import 'admin_dashboard_provider.dart';

class ContentReportsState {
  const ContentReportsState({
    this.reports = const [],
    this.closed = false,
    this.loading = false,
    this.hasMore = false,
    this.page = 0,
    this.error,
  });

  final List<ContentReport> reports;

  /// Showing finished reports instead of open ones.
  final bool closed;
  final bool loading, hasMore;
  final int page;
  final String? error;
}

/// The moderation queue, or the single report a notification points to.
class ContentReportsController extends StateNotifier<ContentReportsState> {
  ContentReportsController(this._repository, this.reportId)
    : super(const ContentReportsState());

  final AdminRepository _repository;
  final String? reportId;
  int _generation = 0;

  Future<void> show({required bool closed}) => _load(closed, 1, const []);
  Future<void> refresh() => _load(state.closed, 1, state.reports);
  Future<void> more() => state.loading || !state.hasMore
      ? Future.value()
      : _load(state.closed, state.page + 1, state.reports);

  Future<void> _load(bool closed, int page, List<ContentReport> shown) async {
    final generation = ++_generation;
    state = ContentReportsState(
      reports: shown,
      closed: closed,
      loading: true,
      page: state.page,
    );
    try {
      final result = await _repository.fetchContentReports(
        closed: closed,
        page: page,
        reportId: reportId,
      );
      if (!mounted || generation != _generation) return;
      state = ContentReportsState(
        reports: [if (page > 1) ...shown, ...result.reports],
        closed: closed,
        page: page,
        hasMore: result.hasMore,
      );
    } catch (error) {
      if (!mounted || generation != _generation) return;
      state = ContentReportsState(
        reports: shown,
        closed: closed,
        page: page - 1,
        hasMore: page > 1,
        error: ApiErrorHandler.getErrorMessage(error),
      );
    }
  }

  /// Records a decision. Returns why it failed, or null.
  Future<String?> decide(
    ContentReport report,
    ReportDecision decision,
    String resolution,
  ) async {
    try {
      await _repository.reviewContentReport(report.id, decision, resolution);
    } catch (error) {
      return ApiErrorHandler.getErrorMessage(error);
    }
    if (mounted) await refresh();
    return null;
  }
}

final contentReportsProvider = StateNotifierProvider.autoDispose
    .family<ContentReportsController, ContentReportsState, String?>(
      (ref, reportId) =>
          ContentReportsController(ref.watch(adminRepositoryProvider), reportId)
            ..refresh(),
    );
