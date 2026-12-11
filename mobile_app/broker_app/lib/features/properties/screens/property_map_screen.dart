import 'package:broker_app/core/maps/listing_map.dart';
import 'package:broker_app/core/maps/map_support.dart';
import 'package:broker_app/core/utils/money_format.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/properties/screens/property_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

class PropertyMapScreen extends StatelessWidget {
  const PropertyMapScreen({
    super.key,
    required this.properties,
    this.isLoading = false,
    this.hasMore = false,
    this.error,
    this.onLoadMore,
    this.onRetry,
    this.cameraKey,
  });
  final List<Property> properties;
  final Object? cameraKey;
  final bool isLoading, hasMore;
  final String? error;
  final VoidCallback? onLoadMore, onRetry;
  @override
  Widget build(BuildContext context) => ListingMap(
    isLoading: isLoading,
    cameraKey: cameraKey,
    hasMore: hasMore,
    error: error,
    onLoadMore: onLoadMore,
    onRetry: onRetry,
    bottomInset: 100,
    listings: properties
        .where((p) => validMapCoordinates(p.latitude, p.longitude))
        .map(
          (p) => MapListing(
            id: p.id,
            title: p.title,
            point: LatLng(p.latitude!, p.longitude!),
            markerPrice: p.price == null
                ? 'Price on request'
                : '${formatMoney(p.price, p.currency, fractionDigits: p.price!.remainder(1) == 0 ? 0 : 2)}${p.category == 'rent' ? ' / month' : ''}',
            price: p.price == null
                ? 'Price on request'
                : '${formatMoney(p.price, p.currency, compact: false, fractionDigits: p.price!.remainder(1) == 0 ? 0 : 2)}${p.category == 'rent' ? ' / month' : ''}',
            address: p.address ?? p.city ?? '',
            imageUrl: p.gallery?.firstOrNull?.url,
            onOpen: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    PropertyDetailScreen(propertyId: p.id, initialProperty: p),
              ),
            ),
          ),
        )
        .toList(),
  );
}
