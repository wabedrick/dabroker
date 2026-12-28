import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/providers/geocoding_provider.dart';
import 'package:broker_app/core/providers/location_provider.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/widgets/browse_controls.dart';
import 'package:broker_app/core/widgets/browse_location_button.dart';
import 'package:broker_app/core/widgets/marketplace_search.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/lodgings/models/lodging_browse_filters.dart';
import 'package:broker_app/features/lodgings/providers/lodging_list_provider.dart';
import 'package:broker_app/features/lodgings/widgets/lodging_browse_widgets.dart';
import 'package:broker_app/core/providers/searched_place_provider.dart';
import 'package:broker_app/features/home/widgets/explore_switcher.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class LodgingListScreen extends ConsumerStatefulWidget {
  const LodgingListScreen({super.key});

  @override
  ConsumerState<LodgingListScreen> createState() => _LodgingListScreenState();
}

class _LodgingListScreenState extends ConsumerState<LodgingListScreen> {
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) ref.read(lodgingListProvider.notifier).refresh();
    });
    _scrollController.addListener(_handleScroll);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_handleScroll)
      ..dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;
    final threshold = 200.0;
    final position = _scrollController.position;
    if (position.maxScrollExtent - position.pixels <= threshold &&
        ref.read(lodgingListProvider).error == null) {
      ref.read(lodgingListProvider.notifier).loadMore();
    }
  }

  void _showFiltersBottomSheet(
    BuildContext context,
    LodgingBrowseFilters currentState,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) {
        return LodgingPriceFiltersSheet(
          initialState: currentState,
          onApply: (minPrice, maxPrice, currency) {
            ref
                .read(lodgingListProvider.notifier)
                .updatePriceFilter(minPrice, maxPrice, currency: currency);
            Navigator.pop(context);
          },
        );
      },
    );
  }

  Widget _searchSummary(LodgingBrowseFilters state) => MarketplaceSearchBar(
    title: state.title(
      ref
          .read(searchedPlaceProvider(SearchedKind.stays))
          .at(state.latitude, state.longitude),
    ),
    summary: state.summary,
    onSearch: () => _showStaySearch(state),
    onFilters: () => _showFiltersBottomSheet(context, state),
    filterTooltip: 'Filter lodgings',
    filtersActive: state.hasFilters,
    onClear: state.hasSearch
        ? ref.read(lodgingListProvider.notifier).clearStaySearch
        : null,
  );

  Future<void> _showStaySearch(LodgingBrowseFilters state) async {
    final selection = await showModalBottomSheet<MarketplaceSearchSelection>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => MarketplaceSearchSheet(
        geocode: ref.read(locationGeocoderProvider),
        isStay: true,
        onResetFilters: () {
          ref.read(locationProvider.notifier).clearLocation();
          ref.read(lodgingListProvider.notifier).resetFilters();
        },
        initial: MarketplaceSearchSelection(
          query:
              state.searchQuery ??
              (state.latitude != null
                  ? ref
                        .read(searchedPlaceProvider(SearchedKind.stays))
                        .at(state.latitude, state.longitude)
                  : ''),
          latitude: state.latitude,
          longitude: state.longitude,
          checkIn: state.checkIn,
          checkOut: state.checkOut,
          guests: state.guests,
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
    ref.read(searchedPlaceProvider(SearchedKind.stays).notifier).state =
        selection.place;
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
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authStateProvider.select((value) => value.user?.id), (
      previous,
      next,
    ) {
      if (previous != next) ref.read(lodgingListProvider.notifier).refresh();
    });
    ref.listen(lodgingListProvider.select((state) => state.error), (
      previous,
      next,
    ) {
      if (next != null && next != previous) {
        final feed = ref.read(lodgingListProvider);
        // Pagination errors have an inline retry; a snackbar can cover it.
        if ((feed.failedPage ?? 1) > 1 && feed.items.isNotEmpty) return;
        ScaffoldMessenger.of(
          context,
        ).showAppSnackBar(AppSnackBar.warning(content: Text(next)));
      }
    });

    final state = ref.watch(
      lodgingListProvider.select((state) => state.browseFilters),
    );

    final colorScheme = Theme.of(context).colorScheme;
    final hasFilter = state.isFiltered;

    return PopScope(
      // When a filter is active, back clears it instead of navigating away
      canPop: !hasFilter,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && hasFilter) {
          ref.read(locationProvider.notifier).clearLocation();
          ref.read(lodgingListProvider.notifier).resetFilters();
        }
      },
      child: Scaffold(
        floatingActionButton: BrowseMapButton(
          heroTag: 'lodging_browse_map',
          onPressed: () {
            context.push(AppRoutes.lodgingMap);
          },
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        body: RefreshIndicator(
          onRefresh: () => ref.read(lodgingListProvider.notifier).refresh(),
          child: CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverAppBar(
                toolbarHeight: 64,
                floating: true,
                snap: true,
                title: const Text('Explore'),
                bottom: const ExploreSwitcher(current: AppRoutes.lodgingsTab),
                actions: [
                  BrowseLocationButton(
                    destination: lodgingListProvider.select(
                      (state) => (
                        state.searchQuery,
                        state.latitude,
                        state.longitude,
                        state.radius,
                        state.north,
                        state.south,
                        state.east,
                        state.west,
                      ),
                    ),
                    active: state.hasArea,
                    onClear: () => ref
                        .read(lodgingListProvider.notifier)
                        .clearLocationFilter(),
                    onLocated: (position) {
                      ref
                              .read(
                                searchedPlaceProvider(
                                  SearchedKind.stays,
                                ).notifier,
                              )
                              .state =
                          null;
                      ref
                          .read(lodgingListProvider.notifier)
                          .searchNear(position.latitude, position.longitude);
                    },
                  ),
                  PopupMenuButton<String>(
                    icon: Icon(
                      Icons.sort,
                      color: state.sortBy != null ? colorScheme.primary : null,
                    ),
                    tooltip: 'Sort by',
                    onSelected: (value) {
                      ref
                          .read(lodgingListProvider.notifier)
                          .updateSortBy(value == 'default' ? null : value);
                    },
                    itemBuilder: (context) {
                      final hasLocation = state.latitude != null;
                      return [
                        const PopupMenuItem(
                          value: 'default',
                          child: Text('Highest rated'),
                        ),
                        PopupMenuItem(
                          value: 'nearest',
                          enabled: hasLocation,
                          child: Text(
                            'Nearest',
                            style: TextStyle(
                              color: hasLocation
                                  ? null
                                  : Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'price_asc',
                          child: Text('Price: Low to High'),
                        ),
                        const PopupMenuItem(
                          value: 'price_desc',
                          child: Text('Price: High to Low'),
                        ),
                      ];
                    },
                  ),
                ],
                backgroundColor: Theme.of(context).scaffoldBackgroundColor,
                surfaceTintColor: Colors.transparent,
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: BrowsePinnedFilters(
                  height: MarketplaceSearchBar.extent(context),
                  child: RepaintBoundary(child: _searchSummary(state)),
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
                  child: RepaintBoundary(
                    child: LodgingFilterTabs(
                      selectedType: state.typeFilter,
                      onFilterSelected: (type) => ref
                          .read(lodgingListProvider.notifier)
                          .updateTypeFilter(type),
                    ),
                  ),
                ),
              ),
              if (state.hasArea)
                SliverToBoxAdapter(
                  child: LodgingAreaBanner(
                    filters: state,
                    onClear: () => ref
                        .read(lodgingListProvider.notifier)
                        .clearLocationFilter(),
                  ),
                ),
              const SliverPadding(
                padding: EdgeInsets.zero,
                sliver: LodgingFeedSliver(),
              ),
            ],
          ),
        ),
      ), // end Scaffold
    ); // end PopScope
  }
}
