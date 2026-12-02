import 'package:broker_app/core/utils/money_format.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/properties/screens/property_detail_screen.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class PropertyMapScreen extends StatefulWidget {
  final List<Property> properties;

  const PropertyMapScreen({super.key, required this.properties});

  @override
  State<PropertyMapScreen> createState() => _PropertyMapScreenState();
}

class _PropertyMapScreenState extends State<PropertyMapScreen> {
  final MapController _mapController = MapController();
  Property? _selectedProperty;

  late List<Property> _validProperties;
  late LatLng _center;

  @override
  void initState() {
    super.initState();
    _recomputeData();
  }

  @override
  void didUpdateWidget(covariant PropertyMapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.properties != widget.properties) {
      _recomputeData();
    }
  }

  void _recomputeData() {
    _validProperties = widget.properties
        .where((p) => p.latitude != null && p.longitude != null)
        .toList(growable: false);

    _center = _calculateCenter(_validProperties);
  }

  static LatLng _calculateCenter(List<Property> validProperties) {
    if (validProperties.isEmpty) {
      return const LatLng(0.3476, 32.5825);
    }

    double latSum = 0;
    double longSum = 0;
    int count = 0;
    for (final p in validProperties) {
      final lat = p.latitude;
      final lng = p.longitude;
      if (lat != null && lng != null && !lat.isNaN && !lng.isNaN) {
        latSum += lat;
        longSum += lng;
        count++;
      }
    }

    if (count == 0) {
      return const LatLng(0.3476, 32.5825);
    }

    final avgLat = latSum / count;
    final avgLong = longSum / count;

    if (avgLat == 0 && avgLong == 0) {
      return const LatLng(0.3476, 32.5825);
    }

    return LatLng(avgLat, avgLong);
  }

  Marker _buildMarker({
    required BuildContext context,
    required Property property,
    required bool isSelected,
  }) {
    final lat = property.latitude;
    final lng = property.longitude;
    if (lat == null || lng == null || lat.isNaN || lng.isNaN) {
      return const Marker(
        point: LatLng(0, 0),
        width: 0,
        height: 0,
        child: SizedBox.shrink(),
      );
    }

    final colorScheme = Theme.of(context).colorScheme;
    final fillColor = isSelected
        ? colorScheme.primary
        : colorScheme.primaryContainer;
    final iconColor = isSelected
        ? colorScheme.onPrimary
        : colorScheme.onPrimaryContainer;

    return Marker(
      point: LatLng(lat, lng),
      width: 50,
      height: 50,
      child: GestureDetector(
        onTap: () {
          setState(() {
            _selectedProperty = property;
          });
          _mapController.move(
            LatLng(lat, lng),
            15.0,
          );
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          decoration: BoxDecoration(
            color: fillColor,
            shape: BoxShape.circle,
            border: Border.all(color: colorScheme.surface, width: 2),
            // Shadows are expensive when you have many markers; only apply to selection.
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: Theme.of(
                        context,
                      ).shadowColor.withValues(alpha: 0.22),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : const [],
          ),
          child: Icon(Icons.home, color: iconColor, size: isSelected ? 30 : 24),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_validProperties.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.location_off_outlined,
                size: 56,
                color: Theme.of(context).colorScheme.outline,
              ),
              const SizedBox(height: 16),
              Text(
                'No properties with GPS coordinates found',
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Try clearing filters or switching back to the list view.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    final selected = _selectedProperty;

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: 11.5,
              // Ensure we don't go out of bounds
              minZoom: 3.0,
              maxZoom: 19.0,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all,
              ),
              onTap: (_, __) {
                if (_selectedProperty != null) {
                  setState(() {
                    _selectedProperty = null;
                  });
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'broker.ug.dabroker',
                maxZoom: 19,
              ),
              MarkerLayer(
                markers: _validProperties.map((p) {
                  return _buildMarker(
                    context: context,
                    property: p,
                    isSelected: selected?.id == p.id,
                  );
                }).toList(),
              ),
              const RichAttributionWidget(
                attributions: [
                  TextSourceAttribution('© OpenStreetMap contributors'),
                ],
              ),
            ],
          ),
        ),
        // Recenter Button
        Positioned(
          top: 16,
          right: 16,
          child: Material(
            elevation: 3,
            shape: const CircleBorder(),
            color: Theme.of(context).colorScheme.surface,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => _mapController.move(_center, 12.0),
              child: Padding(
                padding: const EdgeInsets.all(10.0),
                child: Icon(
                  Icons.my_location_rounded,
                  color: Theme.of(context).colorScheme.primary,
                  size: 22,
                ),
              ),
            ),
          ),
        ),
        if (selected != null)
          Positioned(
            left: 16,
            right: 16,
            bottom: 32,
            child: _PropertyMapCard(property: selected),
          ),
      ],
    );
  }
}

class _PropertyMapCard extends StatelessWidget {
  final Property property;

  const _PropertyMapCard({required this.property});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return GestureDetector(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => PropertyDetailScreen(
              propertyId: property.id,
              initialProperty: property,
            ),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Theme.of(context).shadowColor.withValues(alpha: 0.12),
              blurRadius: 10,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 80,
                height: 80,
                child: property.gallery != null && property.gallery!.isNotEmpty && property.gallery!.first.url != null
                    ? CachedNetworkImage(
                        imageUrl: property.gallery!.first.url!,
                        fit: BoxFit.cover,
                        placeholder: (_, __) => Container(
                          color: colorScheme.surfaceContainerHighest,
                          child: const Center(
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                        errorWidget: (_, __, ___) => Container(
                          color: colorScheme.surfaceContainerHighest,
                          child: Icon(
                            Icons.image_not_supported,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : Container(
                        color: colorScheme.surfaceContainerHighest,
                        child: Icon(
                          Icons.home,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    property.title,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    formatMoney(
                      property.price,
                      property.currency,
                      fractionDigits: 0,
                    ),
                    style: textTheme.bodyMedium?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    property.address ?? 'No address',
                    style: TextStyle(
                      color: colorScheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: colorScheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
