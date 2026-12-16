import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/marketplace_verification.dart';
import '../repositories/dio_verification_repository.dart';
import '../repositories/verification_repository.dart';
import 'verification_controller.dart';

final verificationRepositoryProvider = Provider<VerificationRepository>(
  (ref) => DioVerificationRepository(ref.watch(dioClientProvider).dio),
);

typedef VerificationKey = ({Object route, VerificationTarget target});

final verificationProvider = StateNotifierProvider.autoDispose
    .family<VerificationController, VerificationState, VerificationKey>((
      ref,
      key,
    ) {
      ref.watch(authStateProvider.select((state) => state.user?.id));
      final controller = VerificationController(
        ref.watch(verificationRepositoryProvider),
        key.target,
      );
      controller.loadOverview();
      controller.loadRequirements();
      return controller;
    });
