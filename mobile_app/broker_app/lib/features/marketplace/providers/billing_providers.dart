import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../repositories/billing_repository.dart';
import '../repositories/dio_billing_repository.dart';
import 'billing_controller.dart';

final billingRepositoryProvider = Provider<BillingRepository>((ref) {
  return DioBillingRepository(ref.watch(dioClientProvider).dio);
});

// Route-local keys isolate pagination and commands between independent screens.
// Account changes dispose controllers so late responses cannot reveal old data.
final billingHistoryProvider = StateNotifierProvider.autoDispose
    .family<BillingHistoryController, BillingHistoryState, Object>((
      ref,
      route,
    ) {
      ref.watch(authStateProvider.select((state) => state.user?.id));
      final controller = BillingHistoryController(
        ref.watch(billingRepositoryProvider),
      );
      controller.load();
      return controller;
    });

typedef BillingReceiptKey = ({Object route, String id});

final billingReceiptProvider = StateNotifierProvider.autoDispose
    .family<BillingReceiptController, BillingReceiptState, BillingReceiptKey>((
      ref,
      key,
    ) {
      ref.watch(authStateProvider.select((state) => state.user?.id));
      final controller = BillingReceiptController(
        ref.watch(billingRepositoryProvider),
        key.id,
        allowDevelopmentCancellation: kDebugMode,
      );
      controller.load();
      return controller;
    });
