import 'package:broker_app/core/maps/listing_map.dart';
import 'package:broker_app/core/maps/map_support.dart';
import 'package:broker_app/core/utils/money_format.dart';
import 'package:broker_app/core/widgets/browse_location_button.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:broker_app/features/lodgings/providers/lodging_list_provider.dart';
import 'package:broker_app/features/lodgings/screens/lodging_detail_screen.dart';

class LodgingMapScreen extends ConsumerWidget {
  const LodgingMapScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(lodgingListProvider);
    final notifier = ref.read(lodgingListProvider.notifier);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lodgings map'),
        actions: [
          BrowseLocationButton(
            destination: lodgingListProvider.select(
              (state) => (
                state.searchQuery,
                state.latitude,
                state.longitude,
                state.radius,
                state.north,
                state.south,
                state.east,
                state.west,
              ),
            ),
            active: state.latitude != null || state.north != null,
            onClear: notifier.clearLocationFilter,
            onLocated: (p) => notifier.load(
              latitude: p.latitude,
              longitude: p.longitude,
              radius: 50,
              sortBy: 'nearest',
              clearSearchQuery: true,
              clearBounds: true,
            ),
          ),
        ],
      ),
      body: ListingMap(
        cameraKey:
            '${state.searchQuery}|${state.latitude}|${state.longitude}|${state.typeFilter}|${state.minPrice}|${state.maxPrice}|${state.currency}|${state.checkIn}|${state.checkOut}|${state.guests}',
        isLoading: state.isLoading || state.isRefreshing,
        error: state.error,
        hasMore: state.hasMore,
        onLoadMore: () => notifier.loadMore(),
        onRetry: () => notifier.refresh(),
        onSearchArea: (bounds) => notifier.updateBoundsFilter(
          bounds.north,
          bounds.south,
          bounds.east,
          bounds.west,
        ),
        listings: state.items
            .where((l) => validMapCoordinates(l.latitude, l.longitude))
            .map(
              (l) => MapListing(
                id: l.id,
                title: l.title,
                point: LatLng(l.latitude!, l.longitude!),
                markerPrice: l.pricePerNight == null
                    ? 'Price on request'
                    : '${formatMoney(l.pricePerNight, l.currency, fractionDigits: l.pricePerNight!.remainder(1) == 0 ? 0 : 2)} / night',
                price: l.pricePerNight == null
                    ? 'Price on request'
                    : '${formatMoney(l.pricePerNight, l.currency, compact: false, fractionDigits: l.pricePerNight!.remainder(1) == 0 ? 0 : 2)} / night',
                address: l.address ?? l.city ?? '',
                imageUrl: l.media?.firstOrNull?.url,
                onOpen: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        LodgingDetailScreen(lodgingId: l.id, initialLodging: l),
                  ),
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}
