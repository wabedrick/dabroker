import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'map_support.dart';

class ListingLocationMap extends ConsumerWidget {
  const ListingLocationMap({
    super.key,
    required this.latitude,
    required this.longitude,
    required this.title,
  });
  final double? latitude, longitude;
  final String title;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!validMapCoordinates(latitude, longitude)) {
      return const Text('Map location is not available yet.');
    }
    final point = LatLng(latitude!, longitude!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(height: 220, child: _PointMap(point: point)),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: Text(title)),
                    body: _PointMap(point: point),
                  ),
                ),
              ),
              icon: const Icon(Icons.open_in_full),
              label: const Text('View map'),
            ),
            TextButton.icon(
              onPressed: () => openMapLink(context, ref, mapDirections(point)),
              icon: const Icon(Icons.directions_outlined),
              label: const Text('Directions'),
            ),
          ],
        ),
      ],
    );
  }
}

class _PointMap extends StatelessWidget {
  const _PointMap({required this.point});
  final LatLng point;
  @override
  Widget build(BuildContext context) => FlutterMap(
    key: ValueKey(point),
    options: MapOptions(
      initialCenter: point,
      initialZoom: 14,
      minZoom: 3,
      maxZoom: 19,
      interactionOptions: const InteractionOptions(
        flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
      ),
    ),
    children: [
      const DaBrokerMapTiles(),
      MarkerLayer(
        markers: [
          Marker(
            point: point,
            width: 48,
            height: 48,
            child: Icon(
              Icons.location_on,
              size: 44,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ],
      ),
      const MapAttribution(),
    ],
  );
}
