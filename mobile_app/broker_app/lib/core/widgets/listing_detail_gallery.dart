import 'package:broker_app/core/widgets/photo_placeholder.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Shared gallery with a real full-screen viewer and an accurate page count.
class ListingDetailGallery extends StatefulWidget {
  const ListingDetailGallery({
    super.key,
    required this.images,
    required this.heroTag,
    this.height,
    this.onReport,
  });
  final List<String> images;
  final String heroTag;

  /// Set when the photo runs under the phone's clock: it then has this height
  /// and is darkened at the top so the clock can be read. Otherwise it is 4:3.
  final double? height;

  /// Reports the photo at an index of [images], from the full-screen viewer.
  final void Function(BuildContext context, int index)? onReport;
  @override
  State<ListingDetailGallery> createState() => _ListingDetailGalleryState();
}

class _ListingDetailGalleryState extends State<ListingDetailGallery> {
  final _index = ValueNotifier<int>(0);
  final _controller = PageController(keepPage: false);
  Key _pagerKey = UniqueKey();
  int _revision = 0;
  bool _opening = false;
  @override
  void didUpdateWidget(covariant ListingDetailGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.images, widget.images) ||
        oldWidget.heroTag != widget.heroTag) {
      _revision++;
      _index.value = 0;
      _pagerKey = UniqueKey();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _index.dispose();
    super.dispose();
  }

  Future<void> _openPhotos() async {
    if (_opening || widget.images.isEmpty) return;
    _opening = true;
    final revision = _revision;
    final images = List<String>.unmodifiable(widget.images);
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => _PhotoViewer(
            images: images,
            initialIndex: _index.value,
            onReport: widget.onReport,
            onPageChanged: (value) {
              if (!mounted || revision != _revision) return;
              _index.value = value;
              if (_controller.hasClients) _controller.jumpToPage(value);
            },
          ),
        ),
      );
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final height = widget.height;
    return height == null
        ? AspectRatio(aspectRatio: 4 / 3, child: _photos(context))
        : SizedBox(height: height, child: _photos(context));
  }

  Widget _photos(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Hero(
        tag: widget.heroTag,
        child: widget.images.isEmpty
            ? const _DetailImage(url: '')
            : PageView.builder(
                key: _pagerKey,
                controller: _controller,
                itemCount: widget.images.length,
                onPageChanged: (value) => _index.value = value,
                itemBuilder: (_, index) => Semantics(
                  label:
                      'Photo ${index + 1} of ${widget.images.length}. Open full screen',
                  button: true,
                  child: GestureDetector(
                    onTap: _openPhotos,
                    child: _DetailImage(url: widget.images[index]),
                  ),
                ),
              ),
      ),
      if (widget.height != null && widget.images.isNotEmpty)
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 120,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x8C000000), Color(0x00000000)],
                ),
              ),
            ),
          ),
        ),
      if (widget.images.isNotEmpty)
        Positioned(
          left: 16,
          right: 16,
          bottom: 16,
          child: Align(
            alignment: Alignment.centerRight,
            child: ValueListenableBuilder<int>(
              valueListenable: _index,
              builder: (_, index, _) => FilledButton.tonalIcon(
                onPressed: _openPhotos,
                icon: const Icon(Icons.photo_library_outlined, size: 18),
                label: Text('${index + 1} / ${widget.images.length} photos'),
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              ),
            ),
          ),
        ),
    ],
  );
}

class _PhotoViewer extends StatefulWidget {
  const _PhotoViewer({
    required this.images,
    required this.initialIndex,
    required this.onPageChanged,
    this.onReport,
  });
  final List<String> images;
  final int initialIndex;
  final ValueChanged<int> onPageChanged;
  final void Function(BuildContext context, int index)? onReport;
  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  late final PageController _controller = PageController(
    initialPage: widget.initialIndex,
  );
  late final _index = ValueNotifier<int>(widget.initialIndex);
  @override
  void dispose() {
    _controller.dispose();
    _index.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: ValueListenableBuilder<int>(
        valueListenable: _index,
        builder: (_, index, _) =>
            Text('Photo ${index + 1} of ${widget.images.length}'),
      ),
      leading: IconButton(
        tooltip: 'Close photos',
        icon: const Icon(Icons.close),
        onPressed: () => Navigator.pop(context),
      ),
      actions: [
        if (widget.onReport case final report?)
          IconButton(
            tooltip: 'Report this photo',
            icon: const Icon(Icons.flag_outlined),
            onPressed: () => report(context, _index.value),
          ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: PageView.builder(
              controller: _controller,
              itemCount: widget.images.length,
              onPageChanged: (value) {
                _index.value = value;
                widget.onPageChanged(value);
              },
              itemBuilder: (_, index) => InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: SizedBox.expand(
                  child: _DetailImage(
                    url: widget.images[index],
                    fit: BoxFit.contain,
                    fullScreen: true,
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Swipe to browse · Pinch to zoom',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    ),
  );
}

class _DetailImage extends StatelessWidget {
  const _DetailImage({
    required this.url,
    this.fit = BoxFit.cover,
    this.fullScreen = false,
  });
  final String url;
  final BoxFit fit;
  final bool fullScreen;
  @override
  Widget build(BuildContext context) {
    if (url.isEmpty) return const PhotoUnavailable(label: 'No photos yet');
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final physicalWidth = width * MediaQuery.devicePixelRatioOf(context);
        final decodeWidth =
            ((physicalWidth * (fullScreen ? 2 : 1) / 128).ceil() * 128).clamp(
              fullScreen ? 1600 : 128,
              fullScreen ? 2560 : 1600,
            );
        return CachedNetworkImage(
          imageUrl: url,
          fit: fit,
          memCacheWidth: decodeWidth,
          fadeInDuration: photoFadeIn(context),
          fadeInCurve: Curves.easeOut,
          placeholder: (_, __) => const PhotoLoadingPlaceholder(),
          errorWidget: (_, __, ___) =>
              const PhotoUnavailable(label: 'Photo unavailable'),
        );
      },
    );
  }
}
