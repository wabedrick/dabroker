import 'package:broker_app/core/widgets/app_feedback.dart';
import 'dart:async';
import 'package:broker_app/core/maps/map_support.dart';
import 'package:broker_app/core/providers/location_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/geocoding_provider.dart';
import 'package:latlong2/latlong.dart';

export '../providers/geocoding_provider.dart' show locationGeocoderProvider;

class LocationPickerScreen extends ConsumerStatefulWidget {
  const LocationPickerScreen({
    super.key,
    this.initialLatitude,
    this.initialLongitude,
    this.startNearMe = false,
  });
  final double? initialLatitude, initialLongitude;

  /// Moves the map to the phone's area once it opens.
  final bool startNearMe;
  @override
  ConsumerState<LocationPickerScreen> createState() =>
      _LocationPickerScreenState();
}

class _LocationPickerScreenState extends ConsumerState<LocationPickerScreen> {
  final _mapController = MapController();
  final _searchController = TextEditingController();
  final _selected = ValueNotifier<LatLng?>(null);
  bool _ready = false, _busy = false;
  int _selectionVersion = 0;
  int _requestVersion = 0;
  @override
  void initState() {
    super.initState();
    if (validMapCoordinates(widget.initialLatitude, widget.initialLongitude)) {
      _selected.value = LatLng(
        widget.initialLatitude!,
        widget.initialLongitude!,
      );
    }
  }

  @override
  void dispose() {
    _mapController.dispose();
    _searchController.dispose();
    _selected.dispose();
    super.dispose();
  }

  void _select(LatLng point) {
    if (!mounted || !validMapCoordinates(point.latitude, point.longitude)) {
      return;
    }
    _selected.value = point;
    _selectionVersion++;
    if (_ready) _mapController.move(point, 16);
  }

  /// Shows the phone's area. The phone only gives an approximate position, so
  /// it is never the pin: the person still places that by hand.
  Future<void> _locate() async {
    if (_busy || !_ready) return;
    final version = _selectionVersion;
    final request = ++_requestVersion;
    setState(() => _busy = true);
    final notifier = ref.read(locationProvider.notifier);
    final position = await notifier.getCurrentLocation();
    if (!mounted || request != _requestVersion) return;
    setState(() => _busy = false);
    if (_selectionVersion != version) return;
    if (position != null) {
      _selected.value = null;
      _selectionVersion++;
      _mapController.move(LatLng(position.latitude, position.longitude), 14);
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.info(
          content: const Text(
            'This is your approximate area. Move the map to the exact place.',
          ),
        ),
      );
      return;
    }
    final failure = ref.read(locationProvider);
    ScaffoldMessenger.of(context).showAppSnackBar(
      AppSnackBar.warning(
        content: Text(failure.error ?? 'Move the map or search for a place.'),
        action:
            failure.isServiceDisabled || failure.isPermissionPermanentlyDenied
            ? SnackBarAction(
                label: 'Settings',
                onPressed: () => notifier.openSettings(),
              )
            : null,
      ),
    );
  }

  Future<void> _search(String value) async {
    final query = value.trim();
    if (_busy || query.isEmpty || !_ready) return;
    FocusScope.of(context).unfocus();
    final version = _selectionVersion;
    final request = ++_requestVersion;
    setState(() => _busy = true);
    try {
      final places = await ref
          .read(locationGeocoderProvider)(query)
          .timeout(const Duration(seconds: 10));
      if (!mounted ||
          request != _requestVersion ||
          version != _selectionVersion) {
        return;
      }
      final place = places
          .where((p) => validMapCoordinates(p.latitude, p.longitude))
          .firstOrNull;
      if (place == null) {
        _message('Place not found. Try a nearby area or move the pin.');
      } else {
        _select(LatLng(place.latitude, place.longitude));
      }
    } catch (_) {
      if (mounted &&
          request == _requestVersion &&
          version == _selectionVersion) {
        _message('Could not find that place. Try again or move the map.');
      }
    } finally {
      if (mounted && request == _requestVersion) {
        setState(() => _busy = false);
      }
    }
  }

  void _message(String message) => ScaffoldMessenger.of(
    context,
  ).showAppSnackBar(AppSnackBar.error(content: Text(message)));
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Choose location'),
      actions: [
        IconButton(
          tooltip: 'Show my area',
          onPressed: _busy ? null : _locate,
          icon: const Icon(Icons.my_location),
        ),
      ],
    ),
    body: Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: _selected.value ?? kampalaMapCenter,
            initialZoom: _selected.value == null ? 12 : 16,
            minZoom: 3,
            maxZoom: 19,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
            onMapReady: () {
              _ready = true;
              if (widget.startNearMe) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _locate();
                });
              }
            },
            onPositionChanged: (camera, gesture) {
              if (gesture &&
                  validMapCoordinates(
                    camera.center.latitude,
                    camera.center.longitude,
                  )) {
                _selected.value = camera.center;
                _selectionVersion++;
                _requestVersion++;
                // Manual placement wins immediately over pending GPS/geocoding.
                if (_busy) setState(() => _busy = false);
              }
            },
          ),
          children: const [DaBrokerMapTiles(), MapAttribution()],
        ),
        Center(
          child: IgnorePointer(
            child: Transform.translate(
              offset: const Offset(0, -20),
              child: Icon(
                Icons.location_on,
                size: 48,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
        ),
        Positioned(
          top: 12,
          left: 12,
          right: 12,
          child: Material(
            elevation: 2,
            borderRadius: BorderRadius.circular(20),
            child: TextField(
              controller: _searchController,
              enabled: !_busy,
              textInputAction: TextInputAction.search,
              onSubmitted: _search,
              decoration: InputDecoration(
                hintText: 'Search for a place',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  tooltip: 'Search place',
                  onPressed: _busy
                      ? null
                      : () => _search(_searchController.text),
                  icon: const Icon(Icons.arrow_forward),
                ),
              ),
            ),
          ),
        ),
        if (_busy)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(),
          ),
      ],
    ),
    bottomNavigationBar: SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .4,
        ),
        child: SingleChildScrollView(
          primary: false,
          padding: const EdgeInsets.all(16),
          child: ValueListenableBuilder<LatLng?>(
            valueListenable: _selected,
            builder: (context, selected, _) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  selected == null
                      ? 'Search for a place or move the map to place a pin.'
                      : 'Move the map to fine-tune your pin.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: selected == null || _busy
                      ? null
                      : () => Navigator.pop(
                          context,
                          _mapController.camera.center,
                        ),
                  icon: const Icon(Icons.check),
                  label: const Text('Confirm location'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
