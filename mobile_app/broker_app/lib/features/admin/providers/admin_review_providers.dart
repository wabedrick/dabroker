import 'package:broker_app/core/auth/administration_access.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/admin_review_repository.dart';
import '../data/dio_admin_review_repository.dart';
import '../models/admin_review.dart';
import 'admin_dashboard_provider.dart';
import 'admin_review_controller.dart';

final adminReviewRepositoryProvider = Provider<AdminReviewRepository>(
  (ref) => DioAdminReviewRepository(ref.watch(dioClientProvider).dio),
);

typedef AdminReviewKey = ({Object route, AdminReviewScope scope});

final adminReviewProvider = StateNotifierProvider.autoDispose
    .family<AdminReviewController, AdminReviewState, AdminReviewKey>((
      ref,
      key,
    ) {
      final access = ref.watch(
        authStateProvider.select(
          (state) => (state.user?.id, canAccessAdministration(state.user)),
        ),
      );
      final controller = AdminReviewController(
        ref.watch(adminReviewRepositoryProvider),
        key.scope,
        onChanged: () => ref.invalidate(adminDashboardStatsProvider),
      );
      // Non-staff accounts never request administrative data.
      if (access.$2) controller.load();
      return controller;
    });

typedef InPersonKey = ({Object route, InPersonTarget target});

final inPersonVerificationProvider = StateNotifierProvider.autoDispose
    .family<InPersonVerificationController, InPersonState, InPersonKey>((
      ref,
      key,
    ) {
      // Read, not watched: the controller must notice an account change
      // instead of silently starting over for the new account.
      Reviewer reviewer() {
        final user = ref.read(authStateProvider).user;
        return (
          id: user?.id,
          superAdmin: user?.roles.contains('super_admin') == true,
        );
      }

      return InPersonVerificationController(
        ref.watch(adminReviewRepositoryProvider),
        key.target,
        currentReviewer: reviewer,
      );
    });
