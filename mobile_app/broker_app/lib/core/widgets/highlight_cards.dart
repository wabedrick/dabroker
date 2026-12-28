import 'package:broker_app/core/theme/app_theme.dart';
import 'package:broker_app/core/widgets/photo_placeholder.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

class _Photo extends StatelessWidget {
  const _Photo({required this.url, required this.width});
  final String? url;
  final double width;

  @override
  Widget build(BuildContext context) => url == null || url!.isEmpty
      ? const PhotoUnavailable(iconSize: 32)
      : CachedNetworkImage(
          imageUrl: url!,
          fit: BoxFit.cover,
          memCacheWidth: (width * MediaQuery.devicePixelRatioOf(context))
              .ceil(),
          fadeInDuration: photoFadeIn(context),
          placeholder: (_, _) => const PhotoLoadingPlaceholder(),
          errorWidget: (_, _, _) => const PhotoUnavailable(iconSize: 32),
        );
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, this.icon});
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 15, color: AppColors.brandPrimaryDark),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: AppColors.textPrimary),
          ),
        ),
      ],
    ),
  );
}

/// A paid placement: one large photo with the facts over it.
class FeaturedCard extends StatelessWidget {
  const FeaturedCard({
    super.key,
    required this.title,
    required this.place,
    required this.price,
    required this.photo,
    required this.width,
    required this.onTap,
  });
  final String title, place, price;
  final String? photo;
  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SizedBox(
      width: width,
      child: Material(
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned.fill(
              child: _Photo(url: photo, width: width),
            ),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [.25, .65, 1],
                    colors: [
                      Colors.transparent,
                      Color(0x99000000),
                      Color(0xD9000000),
                    ],
                  ),
                ),
              ),
            ),
            const Positioned(
              top: 12,
              left: 12,
              child: _Pill(label: 'Sponsored'),
            ),
            // Sizes the card: larger text makes it taller instead of clipping.
            Container(
              constraints: BoxConstraints(minHeight: width * .86),
              width: width,
              alignment: Alignment.bottomLeft,
              padding: const EdgeInsets.fromLTRB(18, 56, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.headlineMedium?.copyWith(
                      color: AppColors.white,
                      height: 1.2,
                    ),
                  ),
                  if (place.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      place,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyMedium?.copyWith(color: AppColors.white),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    price,
                    style: text.titleLarge?.copyWith(color: AppColors.white),
                  ),
                ],
              ),
            ),
            Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(onTap: onTap),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A smaller card for a sideways row: photo, title, place, price, [footer].
class HighlightCard extends StatelessWidget {
  const HighlightCard({
    super.key,
    required this.title,
    required this.place,
    required this.price,
    required this.photo,
    required this.width,
    required this.onTap,
    this.pill,
    this.footer,
  });
  final String title, place, price;
  final String? photo;
  final double width;
  final VoidCallback onTap;
  final ({IconData? icon, String label})? pill;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SizedBox(
      width: width,
      child: Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: colors.outlineVariant.withValues(alpha: .7)),
        ),
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 4 / 3,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _Photo(url: photo, width: width),
                    if (pill != null)
                      Positioned(
                        left: 10,
                        right: 10,
                        bottom: 10,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: _Pill(label: pill!.label, icon: pill!.icon),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                    if (place.isNotEmpty)
                      Text(
                        place,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    const SizedBox(height: 6),
                    Text(
                      price,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.brightness == Brightness.dark
                            ? colors.onSurface
                            : colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (footer != null) ...[const SizedBox(height: 6), footer!],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// An icon beside one short line under a card's price.
class HighlightFooter extends StatelessWidget {
  const HighlightFooter({
    super.key,
    required this.icon,
    required this.label,
    this.highlight = false,
  });
  final IconData icon;
  final String label;

  /// Amber, for ratings and running out of time.
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final amber = theme.brightness == Brightness.dark
        ? AppColors.brandSecondary
        : AppColors.amberText;
    return Row(
      children: [
        Icon(
          icon,
          size: 17,
          color: highlight ? amber : theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 4),
        Expanded(child: Text(label, style: theme.textTheme.bodySmall)),
      ],
    );
  }
}
