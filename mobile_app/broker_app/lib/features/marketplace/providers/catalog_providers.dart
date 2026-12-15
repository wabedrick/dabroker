import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../models/listing_organization.dart';
import '../repositories/catalog_repository.dart';
import '../repositories/dio_catalog_repository.dart';
import 'catalog_controller.dart';

final catalogRepositoryProvider = Provider<CatalogRepository>(
  (ref) => DioCatalogRepository(ref.watch(dioClientProvider).dio),
);

typedef CatalogKey = ({
  Object route,
  String? country,
  ListingOrganization? organization,
});

final catalogProvider = StateNotifierProvider.autoDispose
    .family<CatalogController, CatalogState, CatalogKey>((ref, key) {
      ref.watch(authStateProvider.select((state) => state.user?.id));
      final controller = CatalogController(
        ref.watch(catalogRepositoryProvider),
        initialCountry: key.country,
        initialOrganization: key.organization,
        newKey: () => const Uuid().v4(),
        allowSandboxCheckout: kDebugMode,
      );
      controller.load();
      return controller;
    });
