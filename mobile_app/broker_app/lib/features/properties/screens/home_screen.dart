import 'package:broker_app/core/auth/administration_access.dart';
import 'package:broker_app/core/widgets/browse_controls.dart';
import 'package:broker_app/core/widgets/browse_location_button.dart';
import 'package:broker_app/core/validation/browse_price_range.dart';
import 'package:broker_app/core/providers/geocoding_provider.dart';
import 'package:broker_app/core/widgets/marketplace_search.dart';
import '../models/property_amenities.dart';
import 'package:broker_app/core/widgets/skeleton_box.dart';
import 'package:broker_app/features/admin/screens/admin_dashboard_screen.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/notifications/providers/notification_counters_provider.dart';
import 'package:broker_app/features/notifications/screens/notification_screen.dart';
import 'package:broker_app/features/properties/models/property_query_params.dart';
import 'package:broker_app/features/properties/providers/property_list_provider.dart';
import 'package:broker_app/features/properties/screens/property_detail_screen.dart';
import 'package:broker_app/features/properties/screens/property_map_screen.dart';
import 'package:broker_app/features/auctions/screens/auction_list_screen.dart';
import 'package:broker_app/features/properties/widgets/property_card.dart';
import 'package:broker_app/features/properties/widgets/promoted_property_strip.dart';
import 'package:broker_app/features/properties/widgets/property_card_skeleton.dart';
import 'package:broker_app/core/providers/location_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/widgets/app_error_view.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  final _scrollController = ScrollController();
  MarketplaceSearchSelection _lastSearch = const MarketplaceSearchSelection();
  bool _isMapView = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(
      () => ref.read(propertyListProvider.notifier).initialize(),
    );
    _scrollController.addListener(_handleScroll);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollController
      ..removeListener(_handleScroll)
      ..dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(notificationCountersProvider.notifier).refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authStateProvider.select((value) => value.user?.id), (
      previous,
      next,
    ) {
      if (previous != next) ref.read(propertyListProvider.notifier).refresh();
    });
    final params = ref.watch(
      propertyListProvider.select((state) => state.params),
    );
    final canAdminister = ref.watch(
      authStateProvider.select((state) => canAccessAdministration(state.user)),
    );
    final placeLabel = _lastSearch.labelForLocation(
      params.latitude,
      params.longitude,
    );

    final actions = <Widget>[
      IconButton(
        tooltip: 'Browse auctions',
        icon: const Icon(Icons.gavel_outlined),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const AuctionListScreen()),
        ),
      ),
      BrowseLocationButton(
        destination: propertyListProvider.select(
          (state) => (
            state.params.search,
            state.params.latitude,
            state.params.longitude,
            state.params.radiusKm,
          ),
        ),
        active: params.latitude != null,
        onClear: () {
          final params = ref.read(propertyListProvider).params;
          _applyFilters(
            params.copyWith(
              latitude: null,
              longitude: null,
              radiusKm: null,
              sort: params.sort == 'nearest' ? null : params.sort,
            ),
          );
        },
        onLocated: (position) {
          final params = ref.read(propertyListProvider).params;
          _lastSearch = const MarketplaceSearchSelection();
          _applyFilters(
            params.copyWith(
              search: null,
              latitude: position.latitude,
              longitude: position.longitude,
              radiusKm: 50,
              sort: 'nearest',
            ),
          );
        },
      ),
      if (canAdminister) const _AdminDashboardAction(),
      const _NotificationAction(),
    ];

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: RefreshIndicator(
        notificationPredicate: _isMapView
            ? (_) => false
            : defaultScrollNotificationPredicate,
        onRefresh: () async {
          refreshPromotedProperties(ref, params);
          await Future.wait([
            ref.read(propertyListProvider.notifier).refresh(params: params),
            ref.read(notificationCountersProvider.notifier).refresh(),
          ]);
        },
        child: CustomScrollView(
          controller: _scrollController,
          physics: _isMapView
              ? const NeverScrollableScrollPhysics()
              : const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverAppBar(
              floating: true,
              snap: true,
              toolbarHeight: 64,
              title: const Text('Properties'),
              actions: actions,
              backgroundColor: Theme.of(context).scaffoldBackgroundColor,
              surfaceTintColor: Colors.transparent,
            ),
            SliverPersistentHeader(
              pinned: true,
              delegate: BrowsePinnedFilters(
                height: MarketplaceSearchBar.extent(context),
                child: MarketplaceSearchBar(
                  title:
                      params.search ??
                      (params.latitude != null
                          ? (placeLabel.isEmpty
                                ? 'Nearby properties'
                                : placeLabel)
                          : 'Where are you looking?'),
                  summary:
                      '${params.type == 'land' ? 'Land · ' : ''}${params.category == 'rent'
                          ? 'Rent · Monthly prices'
                          : params.category == 'sale'
                          ? 'Buy a property'
                          : 'Buy or rent'} · ${params.currency ?? 'UGX'}',
                  onSearch: () => _showPropertySearch(params),
                  onFilters: () => _showFiltersBottomSheet(context, params),
                  filterTooltip: 'Filter properties',
                  filtersActive:
                      params.type != null ||
                      params.priceMin != null ||
                      params.priceMax != null ||
                      params.amenities?.isNotEmpty == true ||
                      params.sort != null,
                  onClear: params.search != null || params.latitude != null
                      ? () => _applyFilters(
                          params.copyWith(
                            search: null,
                            latitude: null,
                            longitude: null,
                            radiusKm: null,
                            sort: params.sort == 'nearest' ? null : params.sort,
                          ),
                        )
                      : null,
                ),
              ),
            ),
            SliverPersistentHeader(
              pinned: true,
              delegate: BrowsePinnedFilters(
                height:
                    58 +
                    (MediaQuery.textScalerOf(context).scale(14) - 14).clamp(
                      0,
                      24,
                    ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      BrowseFilterChip(
                        label: 'All',
                        icon: Icons.apps_outlined,
                        selected:
                            params.category == null && params.type != 'land',
                        onPressed: () => _applyFilters(
                          params.copyWith(
                            category: null,
                            type: params.type == 'land' ? null : params.type,
                          ),
                        ),
                      ),
                      BrowseFilterChip(
                        label: 'For rent',
                        icon: Icons.key_outlined,
                        selected:
                            params.category == 'rent' && params.type != 'land',
                        onPressed: () => _applyFilters(
                          params.copyWith(
                            category: 'rent',
                            type:
                                params.type == 'bank_property' ||
                                    params.type == 'land'
                                ? null
                                : params.type,
                          ),
                        ),
                      ),
                      BrowseFilterChip(
                        label: 'For sale',
                        icon: Icons.sell_outlined,
                        selected:
                            params.category == 'sale' && params.type != 'land',
                        onPressed: () => _applyFilters(
                          params.copyWith(
                            category: 'sale',
                            type: params.type == 'land' ? null : params.type,
                          ),
                        ),
                      ),
                      BrowseFilterChip(
                        label: 'Land',
                        icon: Icons.landscape_outlined,
                        selected: params.type == 'land',
                        onPressed: () => _applyFilters(
                          params.copyWith(type: 'land', category: null),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // The Property Feed or Interactive Map View
            if (!_isMapView)
              SliverToBoxAdapter(child: PromotedPropertyStrip(params: params)),
            if (_isMapView)
              SliverFillRemaining(
                hasScrollBody: true,
                child: const _PropertyBrowseMap(),
              )
            else
              const SliverPadding(
                padding: EdgeInsets.zero,
                sliver: _PropertyFeedSliver(),
              ),
          ],
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: BrowseMapButton(
        heroTag: 'property_browse_map',
        showList: _isMapView,
        onPressed: () => setState(() => _isMapView = !_isMapView),
      ),
    );
  }

  Future<void> _showPropertySearch(PropertyQueryParams params) async {
    final selection = await showModalBottomSheet<MarketplaceSearchSelection>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => MarketplaceSearchSheet(
        geocode: ref.read(locationGeocoderProvider),
        isStay: false,
        onResetFilters: () {
          ref.read(locationProvider.notifier).clearLocation();
          _applyFilters(const PropertyQueryParams());
        },
        initial: MarketplaceSearchSelection(
          query:
              params.search ??
              _lastSearch.labelForLocation(params.latitude, params.longitude),
          category: params.category,
          latitude: params.latitude,
          longitude: params.longitude,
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
    _lastSearch = selection;
    _applyFilters(
      params.copyWith(
        search: selection.latitude != null || selection.query.isEmpty
            ? null
            : selection.query,
        latitude: selection.latitude,
        longitude: selection.longitude,
        radiusKm: selection.latitude == null ? null : 50,
        sort: selection.latitude != null
            ? 'nearest'
            : params.sort == 'nearest'
            ? null
            : params.sort,
        category: selection.category,
        type: selection.category == 'rent' && params.type == 'bank_property'
            ? null
            : params.type,
      ),
    );
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;
    final threshold = 200.0;
    final position = _scrollController.position;
    if (position.maxScrollExtent - position.pixels <= threshold) {
      ref.read(propertyListProvider.notifier).loadMore();
    }
  }

  void _applyFilters(PropertyQueryParams params) {
    ref
        .read(propertyListProvider.notifier)
        .updateFilters(
          params.copyWith(
            amenities: params.amenities == null
                ? null
                : PropertyAmenities.clean(params.type, params.amenities!),
          ),
        );
  }

  void _showFiltersBottomSheet(
    BuildContext context,
    PropertyQueryParams currentParams,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) {
        return _FiltersBottomSheet(
          initialParams: currentParams,
          onApply: (params) {
            _applyFilters(params);
            Navigator.pop(context);
          },
        );
      },
    );
  }
}

class _PropertyFeedSliver extends ConsumerWidget {
  const _PropertyFeedSliver();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(propertyListProvider);
    if (state.isRefreshing && state.items.isEmpty) {
      return const _PropertyFeedSkeletonSliver();
    }

    if (state.error != null && state.items.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: AppErrorView(
          error: state.error!,
          onRetry: () => ref
              .read(propertyListProvider.notifier)
              .refresh(params: ref.read(propertyListProvider).params),
        ),
      );
    }

    if (!state.isRefreshing && state.items.isEmpty) {
      if (state.params.latitude != null) {
        return SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.location_off_outlined,
                  size: 64,
                  color: Theme.of(context).colorScheme.primary.withAlpha(150),
                ),
                const SizedBox(height: 16),
                Text(
                  'No properties near you',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Try adjusting the search radius\nor viewing all properties.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  onPressed: () {
                    ref
                        .read(propertyListProvider.notifier)
                        .updateFilters(
                          state.params.copyWith(
                            latitude: null,
                            longitude: null,
                            radiusKm: null,
                            sort: state.params.sort == 'nearest'
                                ? null
                                : state.params.sort,
                          ),
                        );
                    ref.read(locationProvider.notifier).clearLocation();
                  },
                  icon: const Icon(Icons.clear),
                  label: const Text('Clear Location Filter'),
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }

      return SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.home_work_outlined,
                size: 64,
                color: Theme.of(context).disabledColor,
              ),
              const SizedBox(height: 16),
              Text(
                'No properties found',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Theme.of(context).disabledColor,
                ),
              ),
              if (state.params.category != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Try changing your filters',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).disabledColor,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final showLoader = state.isLoading;
    final showInlineError = state.error != null && state.items.isNotEmpty;
    final extraCount = (showLoader ? 1 : 0) + (showInlineError ? 1 : 0);
    final indexById = {
      for (var index = 0; index < state.items.length; index++)
        state.items[index].id: index,
    };

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 104),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            if (index >= state.items.length) {
              final extraIndex = index - state.items.length;
              if (showInlineError && extraIndex == 0) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: _InlineError(message: state.error!),
                );
              }

              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              );
            }

            final property = state.items[index];
            return Padding(
              key: ValueKey(property.id),
              padding: const EdgeInsets.only(bottom: 16),
              child: PropertyCard(
                property: property,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => PropertyDetailScreen(
                        propertyId: property.id,
                        initialProperty: property,
                      ),
                    ),
                  );
                },
              ),
            );
          },
          childCount: state.items.length + extraCount,
          findChildIndexCallback: (key) =>
              key is ValueKey<String> ? indexById[key.value] : null,
        ),
      ),
    );
  }
}

class _PropertyBrowseMap extends ConsumerWidget {
  const _PropertyBrowseMap();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(propertyListProvider);
    return PropertyMapScreen(
      properties: state.items,
      cameraKey: state.params,
      isLoading: state.isLoading || state.isRefreshing,
      hasMore: state.hasMore,
      error: state.error,
      onLoadMore: () => ref.read(propertyListProvider.notifier).loadMore(),
      onRetry: () =>
          ref.read(propertyListProvider.notifier).refresh(params: state.params),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isNetworkError =
        message.toLowerCase().contains('internet') ||
        message.toLowerCase().contains('connection') ||
        message.toLowerCase().contains('offline') ||
        message.toLowerCase().contains('timeout');

    final icon = isNetworkError
        ? Icons.wifi_off_rounded
        : Icons.error_outline_rounded;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer.withAlpha(80),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.errorContainer),
      ),
      child: Row(
        children: [
          Icon(icon, color: colorScheme.error),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colorScheme.onErrorContainer,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationAction extends ConsumerWidget {
  const _NotificationAction();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signedIn = ref.watch(
      authStateProvider.select((state) => state.user != null),
    );
    if (!signedIn) return const SizedBox.shrink();

    final state = ref.watch(notificationCountersProvider);
    final tooltip = _NotificationBadge.buildTooltip(state);

    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          IconButton(
            tooltip: tooltip,
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () async {
              final notifier = ref.read(notificationCountersProvider.notifier);
              await notifier.refresh();
              if (context.mounted) {
                await Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const NotificationScreen()),
                );
                await notifier.refresh();
              }
            },
          ),
          Positioned(
            right: 8,
            top: 6,
            child: IgnorePointer(child: _NotificationBadge(state: state)),
          ),
        ],
      ),
    );
  }
}

class _AdminDashboardAction extends StatelessWidget {
  const _AdminDashboardAction();

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Admin dashboard',
      icon: const Icon(Icons.dashboard_customize_outlined),
      onPressed: () {
        Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const AdminDashboardScreen()));
      },
    );
  }
}

class _NotificationBadge extends StatelessWidget {
  const _NotificationBadge({required this.state});

  final NotificationCountersState state;

  static String? buildTooltip(NotificationCountersState state) {
    final counters = state.counters;
    if (counters == null) return 'Notifications';

    final inquiryUnread =
        counters.unreadInquiries + counters.buyerUnreadInquiries;
    final favoriteUnread = counters.unreadFavorites;
    final pendingReservations = counters.pendingReservations;
    final confirmedBookings = counters.confirmedBookings;

    final totalUnread =
        inquiryUnread +
        favoriteUnread +
        pendingReservations +
        confirmedBookings;

    if (totalUnread <= 0) return 'Notifications';

    return 'Unread notifications: $totalUnread\n'
        'Buyer inquiries: ${counters.buyerUnreadInquiries}\n'
        'General inquiries: ${counters.unreadInquiries}\n'
        'Favorite updates: ${counters.unreadFavorites}\n'
        'Pending reservations: ${counters.pendingReservations}\n'
        'Confirmed bookings: ${counters.confirmedBookings}';
  }

  @override
  Widget build(BuildContext context) {
    if (state.isLoading && state.counters == null) {
      return const SkeletonBox(width: 18, height: 18, borderRadius: 9);
    }

    final counters = state.counters;
    if (counters == null) return const SizedBox.shrink();

    final inquiryUnread =
        counters.unreadInquiries + counters.buyerUnreadInquiries;
    final favoriteUnread = counters.unreadFavorites;
    final pendingReservations = counters.pendingReservations;
    final confirmedBookings = counters.confirmedBookings;

    final totalUnread =
        inquiryUnread +
        favoriteUnread +
        pendingReservations +
        confirmedBookings;

    if (totalUnread <= 0) {
      return const SizedBox.shrink();
    }

    final label = totalUnread > 9 ? '9+' : '$totalUnread';

    return Semantics(
      label: 'Unread notifications: $label',
      child: Container(
        constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.error,
          borderRadius: BorderRadius.circular(999),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.onError,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

class _PropertyFeedSkeletonSliver extends StatelessWidget {
  const _PropertyFeedSkeletonSliver();

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: const EdgeInsets.all(16),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate((_, index) {
          return const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: PropertyCardSkeleton(),
          );
        }, childCount: 4),
      ),
    );
  }
}

class _FiltersBottomSheet extends StatefulWidget {
  final PropertyQueryParams initialParams;
  final ValueChanged<PropertyQueryParams> onApply;

  const _FiltersBottomSheet({
    required this.initialParams,
    required this.onApply,
  });

  @override
  State<_FiltersBottomSheet> createState() => _FiltersBottomSheetState();
}

class _FiltersBottomSheetState extends State<_FiltersBottomSheet> {
  String? _priceError;

  void _clearPriceError(String value) {
    if (_priceError != null) setState(() => _priceError = null);
  }

  void _apply() {
    final price = parseBrowsePriceRange(
      _minPriceController.text,
      _maxPriceController.text,
    );
    if (price.error != null) {
      setState(() => _priceError = price.error);
      return;
    }
    widget.onApply(
      _params.copyWith(
        priceMin: price.minimum,
        priceMax: price.maximum,
        amenities: PropertyAmenities.clean(
          _params.type,
          _params.amenities ?? [],
        ),
      ),
    );
  }

  late PropertyQueryParams _params;
  final TextEditingController _minPriceController = TextEditingController();
  final TextEditingController _maxPriceController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _params = widget.initialParams;
    if (_params.priceMin != null) {
      _minPriceController.text = _params.priceMin.toString();
    }
    if (_params.priceMax != null) {
      _maxPriceController.text = _params.priceMax.toString();
    }
  }

  @override
  void dispose() {
    _minPriceController.dispose();
    _maxPriceController.dispose();
    super.dispose();
  }

  void _toggleAmenity(String amenity) {
    setState(() {
      final currentAmenities = _params.amenities?.toList() ?? [];
      if (currentAmenities.contains(amenity)) {
        currentAmenities.remove(amenity);
      } else {
        currentAmenities.add(amenity);
      }
      _params = _params.copyWith(
        amenities: currentAmenities.isEmpty ? null : currentAmenities,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final allAmenities = PropertyAmenities.search(_params.type);

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Filters',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const Divider(),
            const SizedBox(height: 16),
            Text(
              'Property type',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final entry in const <String, String>{
                  '': 'All types',
                  'house': 'House',
                  'apartment': 'Apartment',
                  'land': 'Land',
                  'commercial': 'Commercial',
                  'office': 'Office',
                  'studio': 'Studio',
                  'warehouse': 'Warehouse',
                  'hostel': 'Hostel',
                  'rental': 'Rental',
                  'bank_property': 'Bank-owned',
                }.entries)
                  ChoiceChip(
                    label: Text(entry.value),
                    selected: (_params.type ?? '') == entry.key,
                    onSelected: (_) => setState(() {
                      _params = _params.copyWith(
                        type: entry.key.isEmpty ? null : entry.key,
                        category: entry.key == 'bank_property'
                            ? 'sale'
                            : _params.category,
                        amenities: PropertyAmenities.clean(
                          entry.key,
                          _params.amenities ?? [],
                        ),
                      );
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _params.sort ?? 'recent',
              decoration: const InputDecoration(labelText: 'Sort by'),
              items: [
                const DropdownMenuItem(
                  value: 'recent',
                  child: Text('Newest listings'),
                ),
                const DropdownMenuItem(
                  value: 'price_asc',
                  child: Text('Price: low to high'),
                ),
                const DropdownMenuItem(
                  value: 'price_desc',
                  child: Text('Price: high to low'),
                ),
                if (_params.latitude != null)
                  const DropdownMenuItem(
                    value: 'nearest',
                    child: Text('Nearest'),
                  ),
              ],
              onChanged: (sort) =>
                  setState(() => _params = _params.copyWith(sort: sort)),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.gavel_outlined),
              label: const Text('Browse auctions'),
              onPressed: () {
                Navigator.pop(context);
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AuctionListScreen(),
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Price Range',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'UGX', label: Text('UGX')),
                    ButtonSegment(value: 'USD', label: Text('USD')),
                  ],
                  selected: {_params.currency ?? 'UGX'},
                  onSelectionChanged: (val) {
                    setState(() {
                      _params = _params.copyWith(currency: val.first);
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _minPriceController,
                    decoration: InputDecoration(
                      labelText: 'Min Price',
                      prefixText: (_params.currency ?? 'UGX') == 'UGX'
                          ? 'USh '
                          : '\$ ',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: _clearPriceError,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: TextField(
                    controller: _maxPriceController,
                    decoration: InputDecoration(
                      labelText: 'Max Price',
                      prefixText: (_params.currency ?? 'UGX') == 'UGX'
                          ? 'USh '
                          : '\$ ',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: _clearPriceError,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Amenities', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: allAmenities.map((amenity) {
                final isSelected =
                    _params.amenities?.contains(amenity) ?? false;
                return FilterChip(
                  label: Text(amenity),
                  selected: isSelected,
                  onSelected: (_) => _toggleAmenity(amenity),
                );
              }).toList(),
            ),
            const SizedBox(height: 24),
            if (_priceError != null) ...[
              Text(
                _priceError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      setState(() {
                        _params = _params.copyWith(
                          type: null,
                          sort: null,
                          amenities: null,
                          priceMin: null,
                          priceMax: null,
                          currency: 'UGX',
                        );
                        _minPriceController.clear();
                        _maxPriceController.clear();
                        _priceError = null;
                      });
                    },
                    child: const Text('Clear Filters'),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: FilledButton(
                    onPressed: _apply,
                    child: const Text('Apply'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
