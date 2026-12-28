import 'dart:math' as math;

import 'package:broker_app/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// The frame of a listing page: its photo runs to the top of the screen
/// under floating buttons, and an ordinary app bar with the listing's title
/// takes over once the photo has scrolled away.
class ListingDetailScaffold extends StatefulWidget {
  const ListingDetailScaffold({
    super.key,
    required this.title,
    required this.hasPhotos,
    required this.body,
    this.actions = const [],
    this.loading = false,
    this.onRefresh,
    this.bottomNavigationBar,
  });

  final String title;

  /// The phone's clock and battery icons turn white over a photo, but not
  /// over the pale panel shown when the listing has none.
  final bool hasPhotos;

  /// The scrolling content. It starts with a photo of the given height.
  final Widget Function(double photoHeight) body;

  /// Buttons on the right, each one a circle such as [ListingBarButton].
  final List<Widget> actions;
  final bool loading;

  /// Adds pull-to-refresh when set.
  final Future<void> Function()? onRefresh;
  final Widget? bottomNavigationBar;

  @override
  State<ListingDetailScaffold> createState() => _ListingDetailScaffoldState();
}

class _ListingDetailScaffoldState extends State<ListingDetailScaffold> {
  final _pastPhoto = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _pastPhoto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final barHeight = media.padding.top + kToolbarHeight;
    // A 4:3 photo below the clock, kept shorter on tablets and sideways
    // phones so the title still shows.
    final photoHeight = math.max(
      barHeight + 64,
      math.min(
        media.size.width * 3 / 4 + media.padding.top,
        media.size.height * .55,
      ),
    );
    final onRefresh = widget.onRefresh;
    final body = widget.body(photoHeight);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: ValueListenableBuilder<bool>(
          valueListenable: _pastPhoto,
          builder: (context, pastPhoto, _) => _DetailBar(
            title: widget.title,
            pastPhoto: pastPhoto,
            whiteIcons: widget.hasPhotos && !pastPhoto,
            actions: widget.actions,
          ),
        ),
      ),
      body: Stack(
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: (scroll) {
              // Depth 0 is the page itself, not the photos inside it.
              if (scroll.depth == 0 && scroll.metrics.axis == Axis.vertical) {
                _pastPhoto.value =
                    scroll.metrics.pixels > photoHeight - barHeight;
              }
              return false;
            },
            child: onRefresh == null
                ? body
                : RefreshIndicator(
                    edgeOffset: barHeight,
                    onRefresh: onRefresh,
                    child: body,
                  ),
          ),
          if (widget.loading)
            Positioned(
              top: barHeight,
              left: 0,
              right: 0,
              child: const LinearProgressIndicator(
                semanticsLabel: 'Refreshing details',
              ),
            ),
        ],
      ),
      bottomNavigationBar: widget.bottomNavigationBar,
    );
  }
}

class _DetailBar extends StatelessWidget {
  const _DetailBar({
    required this.title,
    required this.pastPhoto,
    required this.whiteIcons,
    required this.actions,
  });

  final String title;
  final bool pastPhoto;
  final bool whiteIcons;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bars = AppTheme.systemBars(theme);
    return AppBar(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      systemOverlayStyle: whiteIcons
          ? bars.copyWith(
              statusBarIconBrightness: Brightness.light,
              statusBarBrightness: Brightness.dark,
            )
          : bars,
      flexibleSpace: AnimatedOpacity(
        opacity: pastPhoto ? 1 : 0,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            border: Border(
              bottom: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
          ),
          child: const SizedBox.expand(),
        ),
      ),
      automaticallyImplyLeading: false,
      leadingWidth: 64,
      leading: ModalRoute.canPopOf(context) == true
          ? const Center(child: ListingBarButton(child: BackButton()))
          : null,
      titleSpacing: 4,
      centerTitle: false,
      title: pastPhoto ? Text(title) : null,
      actions: [
        for (final action in actions)
          Padding(padding: const EdgeInsets.only(left: 8), child: action),
        const SizedBox(width: 12),
      ],
    );
  }
}

/// A round backing that keeps a button readable on top of a photo.
class ListingBarButton extends StatelessWidget {
  const ListingBarButton({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface.withValues(alpha: .96),
    shape: const CircleBorder(),
    clipBehavior: Clip.antiAlias,
    child: SizedBox.square(dimension: 48, child: child),
  );
}
