import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../repositories/activity_repository.dart';
import '../repositories/dio_activity_repository.dart';
import 'activity_controller.dart';
import 'notification_counters_provider.dart';

final activityRepositoryProvider = Provider<ActivityRepository>(
  (ref) => DioActivityRepository(ref.watch(dioClientProvider).dio),
);

/// The signed-in account's inbox; rebuilt when the account changes.
final activityProvider =
    StateNotifierProvider.autoDispose<ActivityController, ActivityState>((ref) {
      ref.watch(authStateProvider.select((state) => state.user?.id));
      final controller = ActivityController(
        ref.watch(activityRepositoryProvider),
        onReadChanged: () {
          if (ref.exists(notificationCountersProvider)) {
            ref.read(notificationCountersProvider.notifier).refreshAfterRead();
          }
        },
      );
      controller.load();
      return controller;
    });
