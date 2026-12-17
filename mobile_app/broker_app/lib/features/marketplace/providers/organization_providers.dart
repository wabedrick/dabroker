import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../repositories/dio_organization_repository.dart';
import '../repositories/organization_repository.dart';
import 'organization_controller.dart';

final organizationRepositoryProvider = Provider<OrganizationRepository>(
  (ref) => DioOrganizationRepository(ref.watch(dioClientProvider).dio),
);

/// `organizationId` null lists organizations; otherwise its employees.
typedef OrganizationsKey = ({Object route, String? organizationId});

final organizationsProvider = StateNotifierProvider.autoDispose
    .family<OrganizationsController, OrganizationsState, OrganizationsKey>((
      ref,
      key,
    ) {
      ref.watch(authStateProvider.select((state) => state.user?.id));
      final controller = OrganizationsController(
        ref.watch(organizationRepositoryProvider),
        organizationId: key.organizationId,
      );
      controller.load();
      return controller;
    });
