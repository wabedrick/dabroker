import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Shared gallery with a real full-screen viewer and an accurate page count.
class ListingDetailGallery extends StatefulWidget {
  const ListingDetailGallery({
    super.key,
    required this.images,
    required this.heroTag,
  });
  final List<String> images;
  final String heroTag;
  @override
  State<ListingDetailGallery> createState() => _ListingDetailGalleryState();
}

class _ListingDetailGalleryState extends State<ListingDetailGallery> {
  int _index = 0;
  @override
  void didUpdateWidget(covariant ListingDetailGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.images.join('|') != widget.images.join('|')) _index = 0;
  }

  Future<void> _openPhotos() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) =>
            _PhotoViewer(images: widget.images, initialIndex: _index),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 4 / 3,
    child: Stack(
      fit: StackFit.expand,
      children: [
        Hero(
          tag: widget.heroTag,
          child: widget.images.isEmpty
              ? const _DetailImage(url: '')
              : PageView.builder(
                  key: ValueKey(widget.images.join('|')),
                  itemCount: widget.images.length,
                  onPageChanged: (value) => setState(() => _index = value),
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
        if (widget.images.isNotEmpty)
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonalIcon(
                onPressed: _openPhotos,
                icon: const Icon(Icons.photo_library_outlined, size: 18),
                label: Text('${_index + 1} / ${widget.images.length} photos'),
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              ),
            ),
          ),
      ],
    ),
  );
}

class _PhotoViewer extends StatefulWidget {
  const _PhotoViewer({required this.images, required this.initialIndex});
  final List<String> images;
  final int initialIndex;
  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  late final PageController _controller = PageController(
    initialPage: widget.initialIndex,
  );
  late int _index = widget.initialIndex;
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('Photo ${_index + 1} of ${widget.images.length}'),
      leading: IconButton(
        tooltip: 'Close photos',
        icon: const Icon(Icons.close),
        onPressed: () => Navigator.pop(context),
      ),
    ),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: PageView.builder(
              controller: _controller,
              itemCount: widget.images.length,
              onPageChanged: (value) => setState(() => _index = value),
              itemBuilder: (_, index) => InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: SizedBox.expand(
                  child: _DetailImage(
                    url: widget.images[index],
                    fit: BoxFit.contain,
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
  const _DetailImage({required this.url, this.fit = BoxFit.cover});
  final String url;
  final BoxFit fit;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget fallback(String label) => ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.landscape_outlined,
              size: 44,
              color: colors.onSurfaceVariant,
            ),
            const SizedBox(height: 8),
            Text(label, style: Theme.of(context).textTheme.bodyMedium),
          ],
        ),
      ),
    );
    if (url.isEmpty) return fallback('No photos yet');
    return CachedNetworkImage(
      imageUrl: url,
      fit: fit,
      memCacheWidth: 1600,
      fadeInDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 120),
      placeholder: (_, __) => fallback('Loading photo'),
      errorWidget: (_, __, ___) => fallback('Photo unavailable'),
    );
  }
}
