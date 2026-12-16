import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../repositories/dio_owner_statistics_repository.dart';
import '../repositories/owner_statistics_repository.dart';
import 'owner_statistics_controller.dart';

final ownerStatisticsRepositoryProvider = Provider<OwnerStatisticsRepository>(
  (ref) => DioOwnerStatisticsRepository(ref.watch(dioClientProvider).dio),
);

typedef OwnerStatisticsKey = ({
  Object route,
  String country,
  String? organization,
});

final ownerStatisticsProvider = StateNotifierProvider.autoDispose
    .family<
      OwnerStatisticsController,
      OwnerStatisticsState,
      OwnerStatisticsKey
    >((ref, key) {
      ref.watch(authStateProvider.select((state) => state.user?.id));
      final controller = OwnerStatisticsController(
        ref.watch(ownerStatisticsRepositoryProvider),
        (country: key.country, organization: key.organization),
      );
      controller.load();
      return controller;
    });
