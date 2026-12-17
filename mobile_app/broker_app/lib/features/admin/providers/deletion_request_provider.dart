import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/admin_repository.dart';
import 'admin_dashboard_provider.dart';

/// Asks a super admin to delete a record. Busy while the request runs, with
/// the failure message to show; one request at a time.
class DeletionRequestNotifier
    extends StateNotifier<({bool busy, String? error})> {
  DeletionRequestNotifier(this._repository) : super((busy: false, error: null));

  final AdminRepository _repository;

  /// A reason is required so the approving super admin knows why.
  static bool reasonValid(String reason) => reason.trim().length >= 5;

  /// True once the request is recorded.
  Future<bool> submit(String kind, String key, String reason) async {
    if (state.busy || !reasonValid(reason)) return false;
    state = (busy: true, error: null);
    try {
      await _repository.requestDeletion(kind, key, reason.trim());
      if (mounted) state = (busy: false, error: null);
      return true;
    } catch (error) {
      if (mounted) {
        state = (busy: false, error: ApiErrorHandler.getErrorMessage(error));
      }
      return false;
    }
  }
}

final deletionRequestProvider =
    StateNotifierProvider.autoDispose<
      DeletionRequestNotifier,
      ({bool busy, String? error})
    >((ref) => DeletionRequestNotifier(ref.watch(adminRepositoryProvider)));
