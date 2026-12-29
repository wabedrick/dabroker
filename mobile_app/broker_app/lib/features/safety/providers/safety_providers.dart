import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/blocked_person.dart';
import '../models/report_subject.dart';
import '../repositories/safety_repository.dart';

final safetyRepositoryProvider = Provider<SafetyRepository>(
  (ref) => DioSafetyRepository(ref.watch(dioClientProvider).dio),
);

/// How a command ended, with the words to show.
typedef SafetyResult = ({bool done, String message});

/// Runs safety commands. The state is whether one is running; a second tap
/// meanwhile does nothing.
class SafetyActions extends StateNotifier<bool> {
  SafetyActions(this._repository, {this.onBlocksChanged}) : super(false);

  final SafetyRepository _repository;
  final void Function()? onBlocksChanged;

  Future<SafetyResult> _run(Future<String> Function() command) async {
    if (state) return (done: false, message: 'Please wait a moment.');
    state = true;
    try {
      return (done: true, message: await command());
    } catch (error) {
      return (done: false, message: error.toString());
    } finally {
      if (mounted) state = false;
    }
  }

  Future<SafetyResult> report(
    ReportSubject subject,
    ReportReason reason, {
    String? details,
  }) => _run(() => _repository.report(subject, reason, details: details));

  Future<SafetyResult> block(int userId, String name) => _run(() async {
    await _repository.block(userId);
    onBlocksChanged?.call();
    return '$name is blocked.';
  });

  Future<SafetyResult> unblock(int userId, String name) => _run(() async {
    await _repository.unblock(userId);
    onBlocksChanged?.call();
    return '$name is unblocked.';
  });

  Future<SafetyResult> acceptPolicies() => _run(() async {
    await _repository.acceptPolicies();
    return 'Thank you.';
  });
}

final safetyActionsProvider =
    StateNotifierProvider.autoDispose<SafetyActions, bool>(
      (ref) => SafetyActions(
        ref.watch(safetyRepositoryProvider),
        onBlocksChanged: () => ref.invalidate(blockedPeopleProvider),
      ),
    );

final blockedPeopleProvider = FutureProvider.autoDispose<List<BlockedPerson>>((
  ref,
) {
  ref.watch(authStateProvider.select((state) => state.user?.id));
  return ref.watch(safetyRepositoryProvider).blockedPeople();
});
