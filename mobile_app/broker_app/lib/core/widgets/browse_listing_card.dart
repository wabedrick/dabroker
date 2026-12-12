import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';

class BrowseListingCard extends StatelessWidget {
  const BrowseListingCard({
    super.key,
    required this.title,
    required this.location,
    required this.price,
    required this.facts,
    required this.images,
    required this.imageTag,
    required this.onTap,
    required this.saveButton,
    this.badges = const [],
    this.secondaryPrice,
    this.rating,
  });
  final String title, location, price, imageTag;
  final List<String> facts, images, badges;
  final String? secondaryPrice, rating;
  final VoidCallback? onTap;
  final Widget saveButton;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              GestureDetector(
                onTap: onTap,
                child: Hero(
                  tag: imageTag,
                  child: BrowseImageCarousel(images: images),
                ),
              ),
              Positioned(top: 8, right: 8, child: saveButton),
              if (badges.isNotEmpty)
                Positioned(
                  left: 12,
                  bottom: 12,
                  right: 12,
                  child: IgnorePointer(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: badges
                          .map(
                            (label) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: colors.surface.withValues(alpha: 0.96),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                label,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: colors.onSurface,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ),
            ],
          ),
          InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 19,
                      height: 1.25,
                    ),
                  ),
                  if (location.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(
                        location,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  if (facts.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        facts.join('  ·  '),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  if (rating != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(rating!, style: theme.textTheme.bodyMedium),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    price,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                    ),
                  ),
                  if (secondaryPrice != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        secondaryPrice!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class BrowseImageCarousel extends StatefulWidget {
  const BrowseImageCarousel({super.key, required this.images});
  final List<String> images;
  @override
  State<BrowseImageCarousel> createState() => _BrowseImageCarouselState();
}

class _BrowseImageCarouselState extends State<BrowseImageCarousel> {
  final _index = ValueNotifier<int>(0);
  Key _galleryKey = UniqueKey();
  @override
  void didUpdateWidget(covariant BrowseImageCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.images, widget.images)) {
      _index.value = 0;
      _galleryKey = UniqueKey();
    }
  }

  @override
  void dispose() {
    _index.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget placeholder() => ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: Icon(
          Icons.landscape_outlined,
          size: 42,
          color: colors.onSurfaceVariant,
        ),
      ),
    );
    return AspectRatio(
      aspectRatio: 4 / 3,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (widget.images.isEmpty)
            placeholder()
          else
            LayoutBuilder(
              builder: (context, constraints) {
                // Bucket physical pixel widths to reuse decodes across similar slots.
                final physicalWidth =
                    constraints.maxWidth *
                    MediaQuery.devicePixelRatioOf(context);
                final decodeWidth = ((physicalWidth / 128).ceil() * 128)
                    .clamp(128, 2048)
                    .toInt();
                return PageView.builder(
                  key: _galleryKey,
                  itemCount: widget.images.length,
                  onPageChanged: (index) => _index.value = index,
                  itemBuilder: (_, index) => CachedNetworkImage(
                    imageUrl: widget.images[index],
                    fit: BoxFit.cover,
                    memCacheWidth: decodeWidth,
                    fadeInDuration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 120),
                    placeholder: (_, __) => placeholder(),
                    errorWidget: (_, __, ___) => placeholder(),
                  ),
                );
              },
            ),
          if (widget.images.length > 1)
            Positioned(
              top: 12,
              left: 12,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: .65),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: ValueListenableBuilder<int>(
                    valueListenable: _index,
                    builder: (context, index, child) => Text(
                      '${index + 1}/${widget.images.length}',
                      style: const TextStyle(color: Colors.white, fontSize: 12),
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
