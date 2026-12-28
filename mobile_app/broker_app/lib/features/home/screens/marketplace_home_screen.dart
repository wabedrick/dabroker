import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/auth/administration_access.dart';
import 'package:broker_app/core/providers/geocoding_provider.dart';
import 'package:broker_app/core/providers/location_provider.dart';
import 'package:broker_app/core/providers/searched_place_provider.dart';
import 'package:broker_app/core/utils/image_helper.dart';
import 'package:broker_app/core/utils/money_format.dart';
import 'package:broker_app/core/widgets/app_error_view.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/widgets/highlight_cards.dart';
import 'package:broker_app/core/widgets/marketplace_search.dart';
import 'package:broker_app/core/widgets/skeleton_box.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/auctions/models/auction.dart';
import 'package:broker_app/features/auctions/models/auction_display.dart';
import 'package:broker_app/features/auctions/models/auction_moment.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/home/providers/home_providers.dart';
import 'package:broker_app/features/home/widgets/home_search_card.dart';
import 'package:broker_app/features/home/widgets/next_step_card.dart';
import 'package:broker_app/features/lodgings/providers/lodging_list_provider.dart';
import 'package:broker_app/features/notifications/providers/notification_counters_provider.dart';
import 'package:broker_app/features/notifications/widgets/notification_action.dart';
import 'package:broker_app/features/properties/models/property_browse_filters.dart';
import 'package:broker_app/features/properties/models/property_query_params.dart';
import 'package:broker_app/features/properties/providers/property_list_provider.dart';
import 'package:broker_app/features/properties/widgets/featured_property_card.dart';
import 'package:broker_app/features/properties/widgets/property_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The first tab: search, what needs doing next, and a taste of every part of
/// the marketplace.
class MarketplaceHomeScreen extends ConsumerStatefulWidget {
  const MarketplaceHomeScreen({super.key});

  @override
  ConsumerState<MarketplaceHomeScreen> createState() =>
      _MarketplaceHomeScreenState();
}

class _MarketplaceHomeScreenState extends ConsumerState<MarketplaceHomeScreen> {
  late final AppLifecycleListener _lifecycle;
  HomeSearchMode _mode = HomeSearchMode.rent;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        ref.read(notificationCountersProvider.notifier).refresh();
        refreshHomeAuctions(ref);
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final mode = _mode;
    final stay = mode == HomeSearchMode.stay;
    final selection = await showModalBottomSheet<MarketplaceSearchSelection>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => MarketplaceSearchSheet(
        geocode: ref.read(locationGeocoderProvider),
        isStay: stay,
        allowAnyCategory: false,
        initial: MarketplaceSearchSelection(
          category: switch (mode) {
            HomeSearchMode.buy => 'sale',
            HomeSearchMode.rent => 'rent',
            HomeSearchMode.stay => null,
          },
        ),
        locate: () async {
          final position = await ref
              .read(locationProvider.notifier)
              .getCurrentLocation();
          return position == null
              ? null
              : (latitude: position.latitude, longitude: position.longitude);
        },
      ),
    );
    if (!mounted || selection == null) return;
    ref
            .read(
              searchedPlaceProvider(
                stay ? SearchedKind.stays : SearchedKind.properties,
              ).notifier,
            )
            .state =
        selection.place;
    if (stay) {
      ref
          .read(lodgingListProvider.notifier)
          .applyStaySearch(
            query: selection.query,
            latitude: selection.latitude,
            longitude: selection.longitude,
            checkIn: selection.checkIn,
            checkOut: selection.checkOut,
            guests: selection.guests,
          );
    } else {
      ref
          .read(propertyListProvider.notifier)
          .updateFilters(
            const PropertyQueryParams()
                .searched(
                  query: selection.query,
                  latitude: selection.latitude,
                  longitude: selection.longitude,
                  category: selection.category,
                )
                .normalized(),
          );
    }
    context.go(stay ? AppRoutes.lodgingsTab : AppRoutes.properties);
  }

  @override
  Widget build(BuildContext context) {
    final step = ref.watch(homeNextStepProvider);
    final unavailable = ref.watch(homeUnavailableProvider);
    // Home has no app bar to set this, and Welcome leaves white icons behind.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: Theme.of(context).brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: () => Future.wait([
              refreshHome(ref),
              ref.read(notificationCountersProvider.notifier).refresh(),
            ]),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                const _Greeting(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: HomeSearchCard(
                    mode: _mode,
                    onModeChanged: (mode) => setState(() => _mode = mode),
                    onSearch: _search,
                  ),
                ),
                if (step != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: NextStepCard(step: step),
                  ),
                if (unavailable)
                  Padding(
                    padding: const EdgeInsets.only(top: 32),
                    child: AppErrorView(
                      error: ref.watch(homeLatestProvider).error.toString(),
                      onRetry: () => refreshHome(ref),
                    ),
                  )
                else ...const [
                  _Featured(),
                  _Stays(),
                  _LiveAuctions(),
                  _Latest(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Greeting extends ConsumerWidget {
  const _Greeting();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final user = ref.watch(authStateProvider.select((state) => state.user));
    final hour = DateTime.now().hour;
    final time = hour < 12
        ? 'Good morning'
        : hour < 17
        ? 'Good afternoon'
        : 'Good evening';
    final name = user?.name.trim().split(RegExp(r'\s+')).first ?? '';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 4, 0),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? time : '$time, $name',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  'Find your next place.',
                  style: theme.textTheme.displaySmall,
                ),
              ],
            ),
          ),
          if (canAccessAdministration(user))
            IconButton(
              tooltip: 'Admin dashboard',
              icon: const Icon(Icons.dashboard_customize_outlined),
              onPressed: () => context.push(AppRoutes.admin),
            ),
          const NotificationAction(),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.onSeeAll});
  final String title;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 28, 8, 10),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
        ),
        if (onSeeAll != null)
          TextButton(
            onPressed: onSeeAll,
            child: Text('See all', semanticsLabel: 'See all: $title'),
          ),
      ],
    ),
  );
}

/// A titled sideways row. Hidden when it has nothing to show.
class _Row<T> extends StatelessWidget {
  const _Row({
    required this.title,
    required this.items,
    required this.cardWidth,
    required this.card,
    this.onSeeAll,
    this.onRetry,
  });
  final String title;
  final AsyncValue<List<T>> items;
  final double cardWidth;
  final Widget Function(T item, double width) card;
  final VoidCallback? onSeeAll;

  /// Offers another try after a failure; without it the row just hides.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final values = items.valueOrNull;
    if (values != null && values.isEmpty) return const SizedBox.shrink();
    if (values == null && items.hasError && onRetry == null) {
      return const SizedBox.shrink();
    }
    // The next card always peeks in, which shows that the row scrolls.
    final width = cardWidth.clamp(0.0, MediaQuery.sizeOf(context).width * .84);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(title, onSeeAll: onSeeAll),
        if (values == null && items.hasError)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: AppNotice.error(
              message: 'Could not load this part.',
              actionLabel: 'Retry',
              onAction: onRetry,
            ),
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: values == null
                  ? [
                      for (var i = 0; i < 2; i++)
                        SkeletonBox(
                          width: width,
                          height: width * .86,
                          borderRadius: 20,
                        ),
                    ]
                  : [for (final item in values) card(item, width)],
            ),
          ),
      ],
    );
  }
}

String _place(List<String?> parts) => parts
    .whereType<String>()
    .where((part) => part.trim().isNotEmpty)
    .toSet()
    .join(', ');

class _Featured extends ConsumerWidget {
  const _Featured();

  @override
  Widget build(BuildContext context, WidgetRef ref) => _Row<Property>(
    title: 'Featured properties',
    items: ref.watch(homeFeaturedProvider),
    cardWidth: 320,
    card: (property, width) =>
        FeaturedPropertyCard(property: property, width: width),
  );
}

class _Stays extends ConsumerWidget {
  const _Stays();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stays = ref.watch(homeStaysProvider);
    // Only call them top-rated once guests have rated some of them.
    final rated = stays.valueOrNull?.any((stay) => stay.ratingsCount > 0);
    return _Row<Lodging>(
      title: rated == true ? 'Top-rated stays' : 'Places to stay',
      items: stays,
      cardWidth: 230,
      onSeeAll: () => context.go(AppRoutes.lodgingsTab),
      onRetry: () => ref.invalidate(homeStaysProvider),
      card: (stay, width) {
        final media = stay.media?.firstOrNull;
        final url = media?.previewUrl ?? media?.url;
        return HighlightCard(
          title: stay.title,
          place: _place([stay.city, stay.country]),
          price: listingPrice(stay.pricePerNight, stay.currency, per: 'night'),
          photo: url == null ? null : ImageHelper.fixUrl(url),
          width: width,
          footer: stay.ratingsCount == 0
              ? null
              : HighlightFooter(
                  icon: Icons.star_rounded,
                  highlight: true,
                  label:
                      '${stay.averageRating.toStringAsFixed(1)} · ${stay.ratingsCount} ${stay.ratingsCount == 1 ? 'review' : 'reviews'}',
                ),
          onTap: () => context.push(AppRoutes.lodging(stay.id), extra: stay),
        );
      },
    );
  }
}

class _LiveAuctions extends ConsumerWidget {
  const _LiveAuctions();

  @override
  Widget build(BuildContext context, WidgetRef ref) => _Row<Auction>(
    title: 'Live auctions',
    items: ref.watch(homeAuctionsProvider),
    cardWidth: 260,
    onSeeAll: () => context.go(AppRoutes.auctions),
    onRetry: () => ref.invalidate(homeAuctionsProvider),
    card: (auction, width) => HighlightCard(
      title: auction.property?.title ?? 'Property auction',
      place: _place([auction.property?.city, auction.property?.state]),
      price: auctionMoney(auction.currentEffectivePrice, auction.currency),
      photo: propertyCoverPhoto(auction.property),
      width: width,
      pill: (
        icon: Icons.gavel_rounded,
        label: auction.totalBids == 0
            ? 'No bids yet'
            : '${auction.totalBids} ${auction.totalBids == 1 ? 'bid' : 'bids'}',
      ),
      footer: _TimeLeft(auction: auction),
      onTap: () => context.push(AppRoutes.auction(auction.publicId)),
    ),
  );
}

class _TimeLeft extends ConsumerWidget {
  const _TimeLeft({required this.auction});
  final Auction auction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Stands still while another tab or page covers Home.
    final visible =
        TickerMode.of(context) && ModalRoute.of(context)?.isCurrent != false;
    final moment = ref.watch(
      visible
          ? auctionMomentProvider(auction)
          : pausedAuctionMomentProvider(auction),
    );
    return HighlightFooter(
      icon: Icons.schedule_rounded,
      highlight: !moment.ended,
      label: moment.ended
          ? 'Bidding has closed'
          : 'Ends in ${moment.countdown}',
    );
  }
}

class _Latest extends ConsumerWidget {
  const _Latest();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final latest = ref.watch(homeLatestProvider);
    final values = latest.valueOrNull;
    if (values != null && values.isEmpty) return const SizedBox.shrink();
    void seeAll() => context.go(AppRoutes.properties);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionTitle('Latest properties', onSeeAll: seeAll),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: values == null && latest.hasError
              ? AppNotice.error(
                  message: 'Could not load this part.',
                  actionLabel: 'Retry',
                  onAction: () => ref.invalidate(homeLatestProvider),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: values == null
                      ? const [SkeletonBox(height: 280, borderRadius: 20)]
                      : [
                          for (final property in values)
                            PropertyCard(
                              key: ValueKey(property.id),
                              property: property,
                              onTap: () => context.push(
                                AppRoutes.property(property.id),
                                extra: property,
                              ),
                            ),
                          OutlinedButton(
                            onPressed: seeAll,
                            child: const Text('Explore all properties'),
                          ),
                        ],
                ),
        ),
      ],
    );
  }
}
