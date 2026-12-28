import 'package:broker_app/core/utils/image_helper.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// A person's photo in a circle, or their initial when there is none or it
/// cannot be loaded.
class AccountPhoto extends StatelessWidget {
  const AccountPhoto({
    super.key,
    required this.name,
    this.url,
    this.radius = 36,
  });

  final String name;

  /// The server sends an empty string for "no photo".
  final String? url;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trimmed = name.trim();
    final initial = ColoredBox(
      color: theme.colorScheme.primary,
      child: Center(
        child: Text(
          trimmed.isEmpty ? '?' : trimmed.characters.first.toUpperCase(),
          textScaler: TextScaler.noScaling,
          style: theme.textTheme.headlineMedium?.copyWith(
            color: theme.colorScheme.onPrimary,
            fontSize: radius * .85,
            height: 1,
          ),
        ),
      ),
    );
    final photo = url?.trim() ?? '';
    return ExcludeSemantics(
      child: ClipOval(
        child: SizedBox.square(
          dimension: radius * 2,
          child: photo.isEmpty
              ? initial
              : CachedNetworkImage(
                  imageUrl: ImageHelper.fixUrl(photo),
                  fit: BoxFit.cover,
                  memCacheWidth:
                      (radius * 2 * MediaQuery.devicePixelRatioOf(context))
                          .ceil(),
                  placeholder: (_, _) => initial,
                  errorWidget: (_, _, _) => initial,
                ),
        ),
      ),
    );
  }
}
