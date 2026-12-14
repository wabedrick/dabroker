import 'package:broker_app/core/widgets/app_feedback.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:geolocator/geolocator.dart';
import '../providers/location_provider.dart';

const kampalaMapCenter = LatLng(0.3476, 32.5825);

String? mapCoordinateError(
  String? value,
  String other, {
  required bool latitude,
}) {
  final text = value?.trim() ?? '';
  if (text.isEmpty && other.trim().isEmpty) return null;
  if (text.isEmpty) return 'Add both coordinates';
  final number = double.tryParse(text);
  final limit = latitude ? 90 : 180;
  if (number == null || !number.isFinite || number.abs() > limit) {
    return 'Use a value from -$limit to $limit';
  }
  return null;
}

Future<Position?> requestMapLocation(
  BuildContext context,
  WidgetRef ref,
) async {
  final notifier = ref.read(locationProvider.notifier);
  final position = await notifier.getCurrentLocation();
  if (!context.mounted || position != null) return position;
  final failure = ref.read(locationProvider);
  ScaffoldMessenger.of(context).showAppSnackBar(
    AppSnackBar.warning(
      content: Text(failure.error ?? 'Could not get your location.'),
      action: failure.isServiceDisabled || failure.isPermissionPermanentlyDenied
          ? SnackBarAction(
              label: 'Settings',
              onPressed: () => notifier.openSettings(),
            )
          : null,
    ),
  );
  return null;
}

bool validMapCoordinates(double? latitude, double? longitude) =>
    latitude != null &&
    longitude != null &&
    latitude.isFinite &&
    longitude.isFinite &&
    latitude.abs() <= 90 &&
    longitude.abs() <= 180;

final mapTileProviderFactoryProvider = Provider<TileProvider Function()>(
  (ref) =>
      () => NetworkTileProvider(),
);
final mapLinkLauncherProvider = Provider<Future<bool> Function(Uri)>(
  (ref) =>
      (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

Future<void> openMapLink(BuildContext context, WidgetRef ref, Uri uri) async {
  bool opened;
  try {
    opened = await ref.read(mapLinkLauncherProvider)(uri);
  } catch (_) {
    opened = false;
  }
  if (!context.mounted || opened) return;
  ScaffoldMessenger.of(context).showAppSnackBar(
    AppSnackBar.error(
      content: const Text('Could not open the map. Please try again.'),
    ),
  );
}

Uri mapDirections(LatLng point) => Uri.https('www.google.com', '/maps/dir/', {
  'api': '1',
  'destination': '${point.latitude},${point.longitude}',
});

/// Shared on-demand tiles; Flutter Map's built-in cache honours HTTP cache headers.
class DaBrokerMapTiles extends ConsumerStatefulWidget {
  const DaBrokerMapTiles({super.key});
  @override
  ConsumerState<DaBrokerMapTiles> createState() => _DaBrokerMapTilesState();
}

class _DaBrokerMapTilesState extends ConsumerState<DaBrokerMapTiles> {
  late TileProvider _provider;
  bool _failed = false;
  bool _errorScheduled = false;
  int _revision = 0;
  bool _loaded = false, _readyScheduled = false;
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    _provider = ref.read(mapTileProviderFactoryProvider)();
    _timer = Timer(const Duration(seconds: 20), () => _onError(_revision));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _onError(int revision) {
    if (revision != _revision || _failed || _errorScheduled) return;
    _errorScheduled = true;
    _timer?.cancel();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || revision != _revision) return;
      setState(() {
        _failed = true;
        _errorScheduled = false;
      });
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _onReady(int revision) {
    if (_loaded || _readyScheduled || revision != _revision) return;
    _readyScheduled = true;
    _timer?.cancel();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || revision != _revision) return;
      setState(() {
        _loaded = true;
        _readyScheduled = false;
      });
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    final revision = _revision;
    return Stack(
      children: [
        TileLayer(
          key: ValueKey(_revision),
          tileProvider: _provider,
          urlTemplate: const String.fromEnvironment(
            'MAP_TILE_URL',
            defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          ),
          userAgentPackageName: 'broker.ug.dabroker',
          maxNativeZoom: 19,
          evictErrorTileStrategy: EvictErrorTileStrategy.dispose,
          tileBuilder: (context, child, tile) {
            if (tile.imageInfo != null && !tile.loadError) _onReady(revision);
            return Theme.of(context).brightness == Brightness.dark
                ? darkModeTileBuilder(context, child, tile)
                : child;
          },
          errorTileCallback: (_, __, ___) => _onError(revision),
        ),
        if (!_loaded && !_failed)
          const IgnorePointer(
            child: Center(
              child: CircularProgressIndicator(semanticsLabel: 'Loading map'),
            ),
          ),
        if (_failed)
          Positioned(
            top: 72,
            left: 12,
            right: 72,
            child: Material(
              color: Theme.of(context).colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    const Text('Map tiles unavailable'),
                    TextButton(
                      onPressed: () => setState(() {
                        _failed = false;
                        _loaded = false;
                        _errorScheduled = false;
                        _readyScheduled = false;
                        _revision++;
                        _provider = ref.read(mapTileProviderFactoryProvider)();
                        _timer?.cancel();
                        _timer = Timer(
                          const Duration(seconds: 20),
                          () => _onError(_revision),
                        );
                      }),
                      child: const Text('Retry map'),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class MapAttribution extends ConsumerWidget {
  const MapAttribution({super.key, this.bottomInset = 0});
  final double bottomInset;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: EdgeInsets.only(bottom: bottomInset),
    child: Align(
      alignment: Alignment.bottomRight,
      child: Material(
        color: Theme.of(context).colorScheme.surface.withValues(alpha: .95),
        child: TextButton(
          onPressed: () => openMapLink(
            context,
            ref,
            Uri.https('www.openstreetmap.org', '/copyright'),
          ),
          child: Text(
            '© OpenStreetMap contributors',
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ),
      ),
    ),
  );
}
