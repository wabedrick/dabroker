import 'dart:async';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/properties/providers/property_list_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../repositories/dio_promotion_repository.dart';
import '../repositories/promotion_repository.dart';
import 'promotion_controller.dart';

final promotionRepositoryProvider = Provider<PromotionRepository>(
  (ref) => DioPromotionRepository(ref.watch(dioClientProvider).dio),
);
typedef PromotionKey = ({Object route, String propertyId});

final propertyBoostProvider = StateNotifierProvider.autoDispose
    .family<PropertyBoostController, BoostState, PromotionKey>((ref, key) {
      ref.watch(authStateProvider.select((state) => state.user?.id));
      final controller = PropertyBoostController(
        ref.watch(promotionRepositoryProvider),
        key.propertyId,
        now: DateTime.now,
        newKey: () => const Uuid().v4(),
        onReserved: () {
          if (ref.exists(propertyListProvider)) {
            unawaited(ref.read(propertyListProvider.notifier).refresh());
          }
        },
      );
      controller.loadCatalog();
      controller.loadHistory();
      return controller;
    });

final promotionPackagesProvider = StateNotifierProvider.autoDispose
    .family<PromotionPackagesController, PromotionPackagesState, PromotionKey>((
      ref,
      key,
    ) {
      ref.watch(authStateProvider.select((state) => state.user?.id));
      final controller = PromotionPackagesController(
        ref.watch(promotionRepositoryProvider),
        key.propertyId,
        now: DateTime.now,
        newKey: () => const Uuid().v4(),
        allowSandboxCheckout: kDebugMode,
      );
      controller.load();
      return controller;
    });
