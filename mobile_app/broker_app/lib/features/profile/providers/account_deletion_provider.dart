import 'package:broker_app/core/auth/auth_repository.dart';
import 'package:broker_app/core/errors/request_failure.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the account can be deleted, or what must be settled first.
final accountDeletionStatusProvider =
    FutureProvider.autoDispose<AccountDeletionStatus>(
      (ref) => ref.watch(authRepositoryProvider).accountDeletionStatus(),
    );

/// How a deletion request ended.
enum DeletionOutcome { deleted, wrongPassword, refused, ignored }

typedef AccountDeletionState = ({bool deleting, String? error});

/// Sends one deletion request at a time.
class AccountDeletionController extends StateNotifier<AccountDeletionState> {
  AccountDeletionController(this._delete)
    : super((deleting: false, error: null));

  final Future<void> Function(String password) _delete;

  Future<DeletionOutcome> delete(String password) async {
    if (state.deleting || password.isEmpty) return DeletionOutcome.ignored;
    state = (deleting: true, error: null);
    try {
      await _delete(password);
      if (mounted) state = (deleting: false, error: null);
      return DeletionOutcome.deleted;
    } catch (error) {
      final failure = RequestFailure.from(error);
      final wrong = failure.fieldErrors['password']?.firstOrNull;
      if (mounted) state = (deleting: false, error: wrong ?? failure.message);
      return wrong == null
          ? DeletionOutcome.refused
          : DeletionOutcome.wrongPassword;
    }
  }
}

final accountDeletionProvider =
    StateNotifierProvider.autoDispose<
      AccountDeletionController,
      AccountDeletionState
    >(
      (ref) => AccountDeletionController(
        (password) =>
            ref.read(authStateProvider.notifier).deleteAccount(password),
      ),
    );
