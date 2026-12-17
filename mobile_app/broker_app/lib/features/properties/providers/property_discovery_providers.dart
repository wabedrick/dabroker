import 'dart:convert';

import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/property_query_params.dart';
import '../repositories/listing_report_repository.dart';
import '../repositories/promoted_property_repository.dart';
import 'property_list_provider.dart';

final promotedPropertyRepositoryProvider = Provider<PromotedPropertyRepository>(
  (ref) => DioPromotedPropertyRepository(ref.watch(dioClientProvider).dio),
);

final listingReportRepositoryProvider = Provider<ListingReportRepository>(
  (ref) => DioListingReportRepository(ref.watch(dioClientProvider).dio),
);

/// Keyed by the encoded filters so equal filters share one request.
final promotedPropertiesProvider = FutureProvider.autoDispose
    .family<List<Property>, String>((ref, encodedFilters) {
      final filters = Map<String, dynamic>.from(
        jsonDecode(encodedFilters) as Map,
      );
      return ref.watch(promotedPropertyRepositoryProvider).promoted(filters);
    });

String promotedKey(PropertyQueryParams params) =>
    jsonEncode(params.toQueryParameters());

void refreshPromotedProperties(WidgetRef ref, PropertyQueryParams params) =>
    ref.invalidate(promotedPropertiesProvider(promotedKey(params)));

/// One property by ID, for routes that carry only the ID (links).
final propertyByIdProvider = FutureProvider.autoDispose
    .family<Property, String>(
      (ref, id) =>
          ref.watch(propertyRepositoryProvider).fetchPropertyDetail(id),
    );
