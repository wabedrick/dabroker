import 'package:broker_app/core/widgets/photo_placeholder.dart';
import 'package:broker_app/core/utils/image_helper.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'map_support.dart';

class MapListing {
  const MapListing({
    required this.id,
    required this.title,
    required this.price,
    required this.point,
    required this.onOpen,
    this.address = '',
    this.imageUrl,
    this.markerPrice,
  });
  final String id, title, price, address;
  final String? imageUrl;
  final String? markerPrice;
  final LatLng point;
  final VoidCallback onOpen;
}

class ListingMap extends StatefulWidget {
  const ListingMap({
    super.key,
    required this.listings,
    this.isLoading = false,
    this.hasMore = false,
    this.error,
    this.onLoadMore,
    this.onRetry,
    this.onSearchArea,
    this.bottomInset = 64,
    this.cameraKey,
  });
  final List<MapListing> listings;
  final bool isLoading, hasMore;
  final String? error;
  final VoidCallback? onLoadMore, onRetry;
  final ValueChanged<LatLngBounds>? onSearchArea;
  final double bottomInset;
  final Object? cameraKey;
  @override
  State<ListingMap> createState() => _ListingMapState();
}

class _ListingMapState extends State<ListingMap> {
  final _controller = MapController();
  bool _ready = false, _moved = false, _preserveViewport = false;
  bool _areaSearchPending = false;
  bool _choosing = false;
  String? _selectedId;
  List<MapListing> get _valid => widget.listings
      .where((l) => validMapCoordinates(l.point.latitude, l.point.longitude))
      .toList();
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ListingMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final destinationChanged =
        oldWidget.cameraKey != widget.cameraKey && !_areaSearchPending;
    if (destinationChanged) {
      _moved = false;
      _preserveViewport = false;
    }
    if (!_valid.any((listing) => listing.id == _selectedId)) _selectedId = null;
    final oldPoints = oldWidget.listings
        .map((l) => '${l.id}:${l.point}')
        .join('|');
    final points = widget.listings.map((l) => '${l.id}:${l.point}').join('|');
    if ((destinationChanged || oldPoints != points) &&
        !_moved &&
        !_preserveViewport) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _ready) _fit();
      });
    }
  }

  void _fit() {
    final points = _valid.map((l) => l.point).toList();
    if (!_ready || points.isEmpty) return;
    _controller.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(points),
        padding: const EdgeInsets.all(64),
        maxZoom: 16,
      ),
    );
  }

  Future<void> _choose(List<MapListing> group) async {
    if (_choosing) return;
    _choosing = true;
    try {
      var id = group.first.id;
      if (group.length > 1) {
        final chosen = await showModalBottomSheet<String>(
          context: context,
          useSafeArea: true,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (sheetContext) => ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * .65,
            ),
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.all(16),
              itemCount: group.length + 1,
              itemBuilder: (_, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Choose a listing',
                      style: Theme.of(sheetContext).textTheme.titleLarge,
                    ),
                  );
                }
                final listing = group[index - 1];
                return ListTile(
                  title: Text(listing.title),
                  subtitle: Text(listing.price),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pop(sheetContext, listing.id),
                );
              },
            ),
          ),
        );
        if (!mounted || chosen == null) return;
        id = chosen;
      }
      if (_valid.any((listing) => listing.id == id)) {
        setState(() => _selectedId = id);
      }
    } finally {
      _choosing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final listings = _valid;
    final groups = <String, List<MapListing>>{};
    for (final listing in listings) {
      final key =
          '${listing.point.latitude.toStringAsFixed(5)},${listing.point.longitude.toStringAsFixed(5)}';
      (groups[key] ??= []).add(listing);
    }
    final selected = listings.where((l) => l.id == _selectedId).firstOrNull;
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        fit: StackFit.expand,
        children: [
          FlutterMap(
            mapController: _controller,
            options: MapOptions(
              initialCenter: listings.firstOrNull?.point ?? kampalaMapCenter,
              initialZoom: 12,
              minZoom: 3,
              maxZoom: 19,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
              onMapReady: () {
                _ready = true;
                _fit();
              },
              onPositionChanged: (_, gesture) {
                if (gesture && !_moved) setState(() => _moved = true);
              },
              onTap: (_, __) => setState(() => _selectedId = null),
            ),
            children: [
              const DaBrokerMapTiles(),
              MarkerLayer(
                markers: groups.values.map((group) {
                  final listing = group.first;
                  final groupSelected = group.any(
                    (item) => item.id == _selectedId,
                  );
                  return Marker(
                    point: listing.point,
                    width: 128,
                    height:
                        (16 + MediaQuery.textScalerOf(context).scale(14) * 1.5)
                            .clamp(48.0, 120.0),
                    child: Tooltip(
                      message: group.length > 1
                          ? 'Listings at this location'
                          : listing.title,
                      child: Material(
                        color: groupSelected ? colors.primary : colors.surface,
                        shape: StadiumBorder(
                          side: BorderSide(color: colors.outlineVariant),
                        ),
                        elevation: 2,
                        child: InkWell(
                          customBorder: const StadiumBorder(),
                          onTap: () => _choose(group),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            child: Center(
                              child: Text(
                                group.length > 1
                                    ? 'View listings'
                                    : (listing.markerPrice ?? listing.price),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(
                                      color: groupSelected
                                          ? colors.onPrimary
                                          : colors.onSurface,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              MapAttribution(bottomInset: widget.bottomInset >= 100 ? 84 : 0),
            ],
          ),
          Positioned(
            top: 12,
            right: 12,
            child: Material(
              color: colors.surface,
              elevation: 2,
              borderRadius: BorderRadius.circular(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Fit all listings',
                    onPressed: listings.isEmpty
                        ? null
                        : () {
                            setState(() => _moved = false);
                            _preserveViewport = false;
                            _fit();
                          },
                    icon: const Icon(Icons.center_focus_strong),
                  ),
                  IconButton(
                    tooltip: 'Zoom in',
                    onPressed: () {
                      if (_ready) {
                        setState(() => _moved = true);
                        _controller.move(
                          _controller.camera.center,
                          (_controller.camera.zoom + 1).clamp(3, 19),
                        );
                      }
                    },
                    icon: const Icon(Icons.add),
                  ),
                  IconButton(
                    tooltip: 'Zoom out',
                    onPressed: () {
                      if (_ready) {
                        setState(() => _moved = true);
                        _controller.move(
                          _controller.camera.center,
                          (_controller.camera.zoom - 1).clamp(3, 19),
                        );
                      }
                    },
                    icon: const Icon(Icons.remove),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: 12,
            left: 12,
            right: 76,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (widget.error != null &&
                    listings.isNotEmpty &&
                    widget.onRetry != null)
                  FilledButton.tonalIcon(
                    onPressed: widget.isLoading ? null : widget.onRetry,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry listings'),
                  ),
                if (_moved && widget.onSearchArea != null)
                  FilledButton.icon(
                    onPressed: widget.isLoading
                        ? null
                        : () {
                            _preserveViewport = true;
                            _areaSearchPending = true;
                            widget.onSearchArea!(
                              _controller.camera.visibleBounds,
                            );
                            setState(() => _moved = false);
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (mounted) _areaSearchPending = false;
                            });
                          },
                    icon: const Icon(Icons.search),
                    label: const Text('Search this area'),
                  ),
                if (widget.hasMore && widget.onLoadMore != null)
                  FilledButton.tonal(
                    onPressed: widget.isLoading ? null : widget.onLoadMore,
                    child: Text(
                      widget.isLoading ? 'Loading…' : 'Load more listings',
                    ),
                  ),
              ],
            ),
          ),
          if (widget.isLoading)
            const Align(
              alignment: Alignment.topCenter,
              child: LinearProgressIndicator(),
            ),
          if (listings.isEmpty && (widget.error != null || !widget.isLoading))
            Center(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 100, 76, 56),
                child: Material(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(20),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          widget.error != null
                              ? Icons.wifi_off_rounded
                              : Icons.location_off_outlined,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          widget.error != null
                              ? 'Could not load listings'
                              : 'No mapped listings in this search',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'You can adjust your filters or return to the list.',
                          textAlign: TextAlign.center,
                        ),
                        if (widget.error != null && widget.onRetry != null)
                          TextButton(
                            onPressed: widget.onRetry,
                            child: const Text('Retry listings'),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (selected != null)
            Positioned(
              left: 12,
              right: 12,
              bottom: widget.bottomInset + (widget.bottomInset >= 100 ? 44 : 0),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: constraints.maxHeight * .45,
                ),
                child: Material(
                  color: colors.surface,
                  elevation: 4,
                  borderRadius: BorderRadius.circular(20),
                  clipBehavior: Clip.antiAlias,
                  child: SingleChildScrollView(
                    child: InkWell(
                      onTap: selected.onOpen,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (selected.imageUrl?.isNotEmpty == true) ...[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: CachedNetworkImage(
                                  imageUrl: ImageHelper.fixUrl(
                                    selected.imageUrl!,
                                  ),
                                  width: 64,
                                  height: 64,
                                  fit: BoxFit.cover,
                                  memCacheWidth:
                                      (64 *
                                              MediaQuery.devicePixelRatioOf(
                                                context,
                                              ))
                                          .ceil()
                                          .clamp(64, 512),
                                  fadeInDuration: photoFadeIn(context),
                                  placeholder: (_, __) =>
                                      const PhotoLoadingPlaceholder(),
                                  errorWidget: (_, __, ___) =>
                                      const SizedBox.square(
                                        dimension: 64,
                                        child: Icon(Icons.image_outlined),
                                      ),
                                ),
                              ),
                              const SizedBox(width: 12),
                            ],
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    selected.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleSmall,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    selected.price,
                                    style: TextStyle(
                                      color: colors.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (selected.address.isNotEmpty)
                                    Text(
                                      selected.address,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  const SizedBox(height: 8),
                                  const Text('View details →'),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Close map preview',
                              onPressed: () =>
                                  setState(() => _selectedId = null),
                              icon: const Icon(Icons.close),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
