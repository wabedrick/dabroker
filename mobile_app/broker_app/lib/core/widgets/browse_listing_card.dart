import 'package:broker_app/core/theme/app_theme.dart';
import 'package:broker_app/core/widgets/photo_placeholder.dart';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';

/// One short fact under the price, such as "4 beds".
typedef BrowseFact = ({IconData? icon, String label});

/// A label over the photo, with an icon when it says something about trust.
typedef BrowseBadge = ({IconData? icon, String label});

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
    this.rated = false,
    this.kind,
  });
  final String title, location, price, imageTag;
  final List<BrowseFact> facts;
  final List<BrowseBadge> badges;
  final List<String> images;

  /// What is listed, such as "House"; shown before the place.
  final String? kind;

  /// Shows a star before [rating].
  final bool rated;
  final String? secondaryPrice, rating;
  final VoidCallback? onTap;
  final Widget saveButton;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final place = [
      kind,
      location,
    ].whereType<String>().where((text) => text.isNotEmpty).join(' · ');
    final dark = theme.brightness == Brightness.dark;
    final amber = dark ? AppColors.brandSecondary : AppColors.amberText;
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: colors.onSurfaceVariant,
    );
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.7)),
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
                            (badge) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: dark
                                    ? colors.surface.withValues(alpha: 0.96)
                                    : colors.surfaceContainerLowest,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: _IconText(
                                icon: badge.icon,
                                label: badge.label,
                                iconSize: 15,
                                gap: 4,
                                iconColor: colors.primary,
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
                  if (place.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(
                        place,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        price,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: dark ? colors.onSurface : colors.primary,
                          fontWeight: FontWeight.w700,
                          fontSize: 20,
                          height: 1.25,
                        ),
                      ),
                      if (rating != null)
                        _IconText(
                          icon: rated ? Icons.star_rounded : null,
                          label: rating!,
                          gap: 3,
                          iconColor: amber,
                          style: rated ? theme.textTheme.titleSmall : muted,
                        ),
                    ],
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
                  if (facts.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Divider(height: 1, color: colors.outlineVariant),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 14,
                      runSpacing: 8,
                      children: [
                        for (final fact in facts)
                          _IconText(
                            icon: fact.icon,
                            label: fact.label,
                            iconColor: colors.onSurfaceVariant,
                            style: muted,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _IconText extends StatelessWidget {
  const _IconText({
    required this.icon,
    required this.label,
    required this.iconColor,
    required this.style,
    this.iconSize = 18,
    this.gap = 5,
  });
  final IconData? icon;
  final String label;
  final Color iconColor;
  final TextStyle? style;
  final double iconSize, gap;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (icon != null) ...[
        Icon(icon, size: iconSize, color: iconColor),
        SizedBox(width: gap),
      ],
      Flexible(child: Text(label, style: style)),
    ],
  );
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
    return AspectRatio(
      aspectRatio: 4 / 3,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (widget.images.isEmpty)
            const PhotoUnavailable(iconSize: 36)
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
                    fadeInDuration: photoFadeIn(context),
                    fadeInCurve: Curves.easeOut,
                    placeholder: (_, __) => const PhotoLoadingPlaceholder(),
                    errorWidget: (_, __, ___) =>
                        const PhotoUnavailable(iconSize: 36),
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
