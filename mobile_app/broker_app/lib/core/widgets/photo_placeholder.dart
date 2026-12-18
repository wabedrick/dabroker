import 'package:flutter/material.dart';

/// How long a loaded photo takes to fade in over its placeholder.
Duration photoFadeIn(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 280);

/// Shown while a photo downloads: a soft light sweeps across a tinted
/// surface, with no icon, so screens look finished while photos arrive.
/// Holds still when the device asks for reduced motion.
class PhotoLoadingPlaceholder extends StatefulWidget {
  const PhotoLoadingPlaceholder({super.key, this.borderRadius});

  final BorderRadius? borderRadius;

  @override
  State<PhotoLoadingPlaceholder> createState() =>
      _PhotoLoadingPlaceholderState();
}

class _PhotoLoadingPlaceholderState extends State<PhotoLoadingPlaceholder>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  /// Eight passes (12 s) covers a slow download; after that the surface holds
  /// still (the band ends off-screen), so a photo that never arrives doesn't
  /// keep the screen redrawing.
  static const _passes = 8;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _sweep.stop();
    } else if (!_started) {
      _started = true;
      _sweep.repeat(count: _passes);
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = Color.alphaBlend(
      colors.primary.withValues(alpha: dark ? .06 : .04),
      colors.surfaceContainerHigh,
    );
    final light = Color.alphaBlend(
      Colors.white.withValues(alpha: dark ? .06 : .45),
      base,
    );
    return Semantics(
      label: 'Loading photo',
      child: RepaintBoundary(
        child: ClipRRect(
          borderRadius: widget.borderRadius ?? BorderRadius.zero,
          child: AnimatedBuilder(
            animation: _sweep,
            builder: (context, _) {
              // The highlight band travels from beyond the left edge to beyond
              // the right edge, so each pass starts and ends off-screen.
              final t = Curves.easeInOut.transform(_sweep.value);
              final center = -1.0 + 3.0 * t;
              return DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: const Alignment(-1, -.35),
                    end: const Alignment(1, .35),
                    colors: [base, light, base],
                    stops: [
                      ((center - .35) / 2 + .5).clamp(0.0, 1.0),
                      ((center) / 2 + .5).clamp(0.0, 1.0),
                      ((center + .35) / 2 + .5).clamp(0.0, 1.0),
                    ],
                  ),
                ),
                child: const SizedBox.expand(),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Shown when there is no photo or it could not be loaded.
class PhotoUnavailable extends StatelessWidget {
  const PhotoUnavailable({super.key, this.label, this.iconSize = 30});

  final String? label;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final muted = colors.onSurfaceVariant.withValues(alpha: .55);
    return ColoredBox(
      color: colors.surfaceContainerHigh,
      child: Center(
        child: SingleChildScrollView(
          primary: false,
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.photo_outlined,
                size: iconSize,
                color: muted,
                semanticLabel: label == null ? 'No photo' : null,
              ),
              if (label != null) ...[
                const SizedBox(height: 6),
                Text(
                  label!,
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: muted),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// `Image.network(frameBuilder: ...)` that shows [PhotoLoadingPlaceholder]
/// until the first frame, then fades the photo in. Cached photos (decoded
/// synchronously) appear at once.
Widget photoFrameBuilder(
  BuildContext context,
  Widget child,
  int? frame,
  bool wasSynchronouslyLoaded,
) {
  if (wasSynchronouslyLoaded) return child;
  final loaded = frame != null;
  return Stack(
    fit: StackFit.passthrough,
    children: [
      Positioned.fill(
        child: loaded
            // The sweep stops once the photo arrives; a still surface sits
            // behind the fade so nothing keeps animating off-screen.
            ? ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainerHigh,
              )
            : const PhotoLoadingPlaceholder(),
      ),
      AnimatedOpacity(
        opacity: loaded ? 1 : 0,
        duration: photoFadeIn(context),
        curve: Curves.easeOut,
        child: child,
      ),
    ],
  );
}
