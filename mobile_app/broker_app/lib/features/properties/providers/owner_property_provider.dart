import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/marketplace/providers/owner_listing_feed.dart';
import 'package:broker_app/features/properties/providers/property_list_provider.dart';
import 'package:broker_app/features/properties/repositories/property_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final ownerPropertiesProvider = StateNotifierProvider.autoDispose
    .family<OwnerPropertiesNotifier, OwnerListingState<Property>, String?>((
      ref,
      status,
    ) {
      ref.watch(authStateProvider.select((s) => s.user?.id));
      return OwnerPropertiesNotifier(
        ref.watch(propertyRepositoryProvider),
        status,
        onChanged: () {
          if (ref.exists(propertyListProvider)) {
            ref.read(propertyListProvider.notifier).refresh();
          }
        },
      );
    });

class OwnerPropertiesNotifier extends OwnerListingFeed<Property> {
  OwnerPropertiesNotifier(
    PropertyRepository repository,
    String? status, {
    void Function()? onChanged,
  }) : super(
         fetch: (page) async {
           final response = await repository.fetchOwnerProperties(
             page: page,
             perPage: 20,
             status: status,
           );
           return OwnerListingPage(
             response.data,
             response.meta.currentPage,
             response.meta.lastPage,
           );
         },
         idOf: (property) => property.id,
         deleteListing: repository.deleteProperty,
         updateAvailability: (id, value) =>
             repository.updateProperty(id, {'is_available': value}),
         accept: (property) => status == null || property.status == status,
         onChanged: onChanged,
       );
}
