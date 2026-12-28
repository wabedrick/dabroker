import 'package:go_router/go_router.dart';
import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/auth/administration_access.dart';
import 'package:broker_app/core/widgets/browse_controls.dart';
import 'package:broker_app/core/widgets/browse_location_button.dart';
import 'package:broker_app/core/providers/geocoding_provider.dart';
import 'package:broker_app/core/widgets/marketplace_search.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/notifications/providers/notification_counters_provider.dart';
import 'package:broker_app/features/properties/models/property_query_params.dart';
import 'package:broker_app/features/properties/providers/property_list_provider.dart';
import 'package:broker_app/features/properties/screens/property_map_screen.dart';
import 'package:broker_app/features/properties/providers/property_discovery_providers.dart';
import 'package:broker_app/features/properties/widgets/promoted_property_strip.dart';
import 'package:broker_app/core/providers/location_provider.dart';
import 'package:broker_app/core/providers/searched_place_provider.dart';
import 'package:broker_app/features/home/widgets/explore_switcher.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:broker_app/features/notifications/widgets/notification_action.dart';
import 'package:broker_app/features/properties/models/property_browse_filters.dart';
import 'package:broker_app/features/properties/widgets/property_browse_feed.dart';
import 'package:broker_app/features/properties/widgets/property_filters_sheet.dart';

class PropertyListScreen extends ConsumerStatefulWidget {
  const PropertyListScreen({super.key});

  @override
  ConsumerState<PropertyListScreen> createState() => _PropertyListScreenState();
}

class _PropertyListScreenState extends ConsumerState<PropertyListScreen> {
  final _scrollController = ScrollController();
  bool _isMapView = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(propertyListProvider.notifier).initialize(),
    );
    _scrollController.addListener(_handleScroll);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_handleScroll)
      ..dispose();
    super.dispose();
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
    final placeLabel = ref
        .read(searchedPlaceProvider(SearchedKind.properties))
        .at(params.latitude, params.longitude);

    final actions = <Widget>[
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
          // Location only: a typed search stays.
          _applyFilters(params.withoutPlace().copyWith(search: params.search));
        },
        onLocated: (position) {
          final params = ref.read(propertyListProvider).params;
          ref
                  .read(searchedPlaceProvider(SearchedKind.properties).notifier)
                  .state =
              null;
          _applyFilters(params.near(position.latitude, position.longitude));
        },
      ),
      if (canAdminister) const _AdminDashboardAction(),
      const NotificationAction(),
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
              title: const Text('Explore'),
              bottom: const ExploreSwitcher(current: AppRoutes.properties),
              actions: actions,
              backgroundColor: Theme.of(context).scaffoldBackgroundColor,
              surfaceTintColor: Colors.transparent,
            ),
            SliverPersistentHeader(
              pinned: true,
              delegate: BrowsePinnedFilters(
                height: MarketplaceSearchBar.extent(context),
                child: MarketplaceSearchBar(
                  title: params.title(placeLabel),
                  summary: params.summary,
                  onSearch: () => _showPropertySearch(params),
                  onFilters: () => _showFiltersBottomSheet(context, params),
                  filterTooltip: 'Filter properties',
                  filtersActive: params.hasFilters,
                  onClear: params.hasPlace
                      ? () => _applyFilters(params.withoutPlace())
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
                        label: 'For rent',
                        icon: Icons.key_outlined,
                        selected: params.showsRent,
                        onPressed: () => _applyFilters(params.forRent()),
                      ),
                      BrowseFilterChip(
                        label: 'For sale',
                        icon: Icons.sell_outlined,
                        selected: params.showsSale,
                        onPressed: () => _applyFilters(params.forSale()),
                      ),
                      BrowseFilterChip(
                        label: 'Land',
                        icon: Icons.landscape_outlined,
                        selected: params.showsLand,
                        onPressed: () => _applyFilters(params.landOnly()),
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
                sliver: PropertyFeedSliver(),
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
        allowAnyCategory: params.type == 'land',
        onResetFilters: () {
          ref.read(locationProvider.notifier).clearLocation();
          _applyFilters(const PropertyQueryParams());
        },
        initial: MarketplaceSearchSelection(
          query:
              params.search ??
              ref
                  .read(searchedPlaceProvider(SearchedKind.properties))
                  .at(params.latitude, params.longitude),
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
    ref.read(searchedPlaceProvider(SearchedKind.properties).notifier).state =
        selection.place;
    _applyFilters(
      params.searched(
        query: selection.query,
        latitude: selection.latitude,
        longitude: selection.longitude,
        category: selection.category,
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

  void _applyFilters(PropertyQueryParams params) => ref
      .read(propertyListProvider.notifier)
      .updateFilters(params.normalized());

  void _showFiltersBottomSheet(
    BuildContext context,
    PropertyQueryParams currentParams,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) {
        return PropertyFiltersSheet(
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

class _AdminDashboardAction extends StatelessWidget {
  const _AdminDashboardAction();

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Admin dashboard',
      icon: const Icon(Icons.dashboard_customize_outlined),
      onPressed: () {
        context.push(AppRoutes.admin);
      },
    );
  }
}
