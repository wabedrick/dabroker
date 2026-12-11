import 'package:broker_app/core/widgets/browse_controls.dart';
import 'package:broker_app/features/lodgings/widgets/lodging_card.dart';
import 'package:intl/intl.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/lodgings/providers/lodging_list_provider.dart';
import 'package:broker_app/features/lodgings/screens/lodging_map_screen.dart';
import 'package:broker_app/core/widgets/marketplace_search.dart';
import 'package:broker_app/core/providers/location_provider.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/app_error_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Maps a lodging type key to a user-friendly plural label.
String _formatTypeLabel(String type) {
  switch (type.toLowerCase()) {
    case 'hotel':
    case 'hotels':
      return 'Hotels';
    case 'hostel':
    case 'hostels':
      return 'Hostels';
    case 'resort':
    case 'resorts':
      return 'Resorts';
    case 'lodge':
    case 'lodges':
      return 'Lodges';
    case 'apartment':
    case 'apartments':
      return 'Apartments';
    case 'villa':
    case 'villas':
      return 'Villas';
    case 'guest_house':
    case 'guest_houses':
    case 'guesthouse':
      return 'Guest Houses';
    case 'campsite':
    case 'campsites':
      return 'Campsites';
    case 'bnb':
      return 'B&Bs';
    default:
      final clean = type.replaceAll('_', ' ').toLowerCase();
      if (clean.isEmpty) return type;
      final capitalized = clean
          .split(' ')
          .map((word) {
            if (word.isEmpty) return '';
            return '${word[0].toUpperCase()}${word.substring(1)}';
          })
          .join(' ');
      return capitalized.endsWith('s') ? capitalized : '${capitalized}s';
  }
}

/// Maps a lodging type key to a singular user-friendly label (for empty states).
String _formatTypeLabelSingular(String type) {
  final plural = _formatTypeLabel(type);
  if (plural == 'B&Bs') return 'B&B';
  if (plural.endsWith('Houses')) return plural.substring(0, plural.length - 1);
  if (plural.endsWith('es') && plural.length > 5) {
    if (plural == 'Lodges') return 'Lodge';
    if (plural == 'Campsites') return 'Campsite';
  }
  if (plural.endsWith('s')) return plural.substring(0, plural.length - 1);
  return plural;
}

class LodgingListScreen extends ConsumerStatefulWidget {
  const LodgingListScreen({super.key});

  @override
  ConsumerState<LodgingListScreen> createState() => _LodgingListScreenState();
}

class _LodgingListScreenState extends ConsumerState<LodgingListScreen> {
  final _scrollController = ScrollController();
  MarketplaceSearchSelection _lastSearch = const MarketplaceSearchSelection();

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(lodgingListProvider.notifier).load());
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
    if (position.maxScrollExtent - position.pixels <= threshold) {
      ref.read(lodgingListProvider.notifier).loadMore();
    }
  }

  Future<void> _handleNearMe() async {
    final notifier = ref.read(lodgingListProvider.notifier);
    final state = ref.read(lodgingListProvider);

    // If already filtering by location, clear it
    if (state.latitude != null) {
      notifier.clearLocationFilter();
      ref.read(locationProvider.notifier).clearLocation();
      return;
    }

    final locationStateNotifier = ref.read(locationProvider.notifier);
    final position = await locationStateNotifier.getCurrentLocation();

    if (!mounted) return;

    final locationState = ref.read(locationProvider);

    if (locationState.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(locationState.error!),
          action:
              (locationState.isServiceDisabled ||
                  locationState.isPermissionPermanentlyDenied)
              ? SnackBarAction(
                  label: 'Settings',
                  onPressed: () => locationStateNotifier.openSettings(),
                )
              : null,
        ),
      );
      return;
    }

    if (position != null) {
      _lastSearch = const MarketplaceSearchSelection();
      notifier.updateLocationFilter(
        position.latitude,
        position.longitude,
        50, // 50km radius
      );
    }
  }

  void _showFiltersBottomSheet(
    BuildContext context,
    LodgingListState currentState,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) {
        return _LodgingFiltersBottomSheet(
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

  String _datesLabel(LodgingListState state) =>
      state.checkIn == null || state.checkOut == null
      ? 'Any dates'
      : '${DateFormat('MMM d').format(state.checkIn!)}–${DateFormat('MMM d').format(state.checkOut!)}';

  Widget _searchSummary(LodgingListState state) => MarketplaceSearchBar(
    title: state.searchQuery?.isNotEmpty == true
        ? state.searchQuery!
        : state.latitude != null
        ? (_lastSearch.labelForLocation(state.latitude, state.longitude).isEmpty
              ? 'Nearby stays'
              : _lastSearch.labelForLocation(state.latitude, state.longitude))
        : 'Where would you like to stay?',
    summary:
        '${_datesLabel(state)} · ${state.guests} ${state.guests == 1 ? 'guest' : 'guests'}',
    onSearch: () => _showStaySearch(state),
    onFilters: () => _showFiltersBottomSheet(context, state),
    filterTooltip: 'Filter lodgings',
    filtersActive:
        state.minPrice != null ||
        state.maxPrice != null ||
        state.typeFilter != null ||
        state.sortBy != null,
    onClear:
        state.searchQuery != null ||
            state.latitude != null ||
            state.checkIn != null ||
            state.guests != 1
        ? () => ref
              .read(lodgingListProvider.notifier)
              .load(
                clearSearchQuery: true,
                clearLatLng: true,
                clearBounds: true,
                clearDates: true,
                guests: 1,
                clearSortBy: state.sortBy == 'nearest',
              )
        : null,
  );

  Future<void> _showStaySearch(LodgingListState state) async {
    final selection = await showModalBottomSheet<MarketplaceSearchSelection>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => MarketplaceSearchSheet(
        isStay: true,
        onResetFilters: () =>
            ref.read(lodgingListProvider.notifier).resetFilters(),
        initial: MarketplaceSearchSelection(
          query:
              state.searchQuery ??
              (state.latitude != null
                  ? _lastSearch.labelForLocation(
                      state.latitude,
                      state.longitude,
                    )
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
    _lastSearch = selection;
    // One load commits the whole draft and preserves type and price filters.
    ref
        .read(lodgingListProvider.notifier)
        .load(
          search: selection.latitude != null || selection.query.isEmpty
              ? null
              : selection.query,
          clearSearchQuery:
              selection.latitude != null || selection.query.isEmpty,
          latitude: selection.latitude,
          longitude: selection.longitude,
          radius: selection.latitude == null ? null : 50,
          clearLatLng: selection.latitude == null,
          clearBounds: true,
          clearSortBy: selection.latitude == null && state.sortBy == 'nearest',
          checkIn: selection.checkIn,
          checkOut: selection.checkOut,
          clearDates: selection.checkIn == null,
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
    ref.listen(lodgingListProvider, (previous, next) {
      if (next.error != null && next.error != previous?.error) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(next.error!)));
      }
    });

    final state = ref.watch(lodgingListProvider);

    final colorScheme = Theme.of(context).colorScheme;
    final hasMappableLodgings = state.items.any(
      (l) => l.latitude != null && l.longitude != null,
    );

    final hasFilter =
        state.searchQuery != null ||
        state.latitude != null ||
        state.longitude != null ||
        state.typeFilter != null ||
        state.checkIn != null ||
        state.minPrice != null ||
        state.maxPrice != null ||
        state.guests != 1 ||
        state.sortBy != null ||
        state.north != null;

    return PopScope(
      // When a filter is active, back clears it instead of navigating away
      canPop: !hasFilter,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && hasFilter) {
          ref.read(lodgingListProvider.notifier).resetFilters();
        }
      },
      child: Scaffold(
        floatingActionButton: hasMappableLodgings
            ? BrowseMapButton(
                heroTag: 'lodging_browse_map',
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const LodgingMapScreen()),
                  );
                },
              )
            : null,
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
                title: const Text('Lodgings'),
                actions: [
                  Consumer(
                    builder: (context, ref, child) {
                      final locState = ref.watch(locationProvider);
                      final isLocating = locState.isLoading;
                      return IconButton(
                        icon: isLocating
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(
                                state.latitude != null
                                    ? Icons.location_on
                                    : Icons.location_on_outlined,
                                color: state.latitude != null
                                    ? colorScheme.primary
                                    : null,
                              ),
                        tooltip: state.latitude != null
                            ? 'Clear location'
                            : 'Near me',
                        onPressed: isLocating ? null : _handleNearMe,
                      );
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
                  child: _searchSummary(state),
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
                  child: _LodgingFilterTabs(
                    selectedType: state.typeFilter,
                    budgetLabel: searchBudgetLabel(
                      state.minPrice,
                      state.maxPrice,
                      state.currency ?? 'UGX',
                      'night',
                    ),
                    budgetActive:
                        state.minPrice != null || state.maxPrice != null,
                    onBudget: () => _showFiltersBottomSheet(context, state),
                    onFilterSelected: (type) => ref
                        .read(lodgingListProvider.notifier)
                        .updateTypeFilter(type),
                  ),
                ),
              ),
              if (state.latitude != null || state.north != null)
                SliverToBoxAdapter(
                  child: Container(
                    width: double.infinity,
                    color: colorScheme.primaryContainer,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.my_location,
                          size: 16,
                          color: colorScheme.onPrimaryContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            () {
                              final label = state.typeFilter != null
                                  ? _formatTypeLabel(state.typeFilter!)
                                  : 'Lodgings';
                              return state.latitude != null
                                  ? 'Showing $label near selected location'
                                  : 'Showing $label in selected area';
                            }(),
                            style: TextStyle(
                              color: colorScheme.onPrimaryContainer,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => ref
                              .read(lodgingListProvider.notifier)
                              .clearLocationFilter(),
                          icon: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: colorScheme.onPrimaryContainer,
                          ),
                          tooltip: 'Clear location filter',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              SliverPadding(
                padding: EdgeInsets.zero,
                sliver: _LodgingList(state: state),
              ),
            ],
          ),
        ),
      ), // end Scaffold
    ); // end PopScope
  }
}

class _LodgingFilterTabs extends StatelessWidget {
  const _LodgingFilterTabs({
    required this.selectedType,
    required this.onFilterSelected,
    required this.budgetLabel,
    required this.budgetActive,
    required this.onBudget,
  });
  final String? selectedType;
  final String budgetLabel;
  final bool budgetActive;
  final VoidCallback onBudget;
  final ValueChanged<String?> onFilterSelected;
  static const tabs = [
    (label: 'All', value: null, icon: Icons.apps_outlined),
    (label: 'Hotels', value: 'hotel', icon: Icons.hotel_outlined),
    (label: 'Resorts', value: 'resort', icon: Icons.beach_access_outlined),
    (label: 'Lodges', value: 'lodge', icon: Icons.forest_outlined),
    (label: 'Villas', value: 'villa', icon: Icons.villa_outlined),
    (label: 'Guesthouses', value: 'guest_house', icon: Icons.home_outlined),
    (label: 'Cabins', value: 'cabin', icon: Icons.cabin_outlined),
    (label: 'Camping', value: 'campsite', icon: Icons.terrain_outlined),
    (label: 'B&B', value: 'bnb', icon: Icons.free_breakfast_outlined),
  ];
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      children: [
        BrowseFilterChip(
          label: budgetLabel,
          icon: Icons.payments_outlined,
          selected: budgetActive,
          onPressed: onBudget,
        ),
        for (final tab in tabs)
          BrowseFilterChip(
            label: tab.label,
            icon: tab.icon,
            selected: selectedType == tab.value,
            onPressed: () => onFilterSelected(tab.value),
          ),
      ],
    ),
  );
}

class _LodgingFeedSkeletonSliver extends StatelessWidget {
  const _LodgingFeedSkeletonSliver();

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 104),
      sliver: SliverList.separated(
        itemCount: 4,
        separatorBuilder: (_, __) => const SizedBox(height: 16),
        itemBuilder: (context, index) {
          return const _LodgingCardSkeleton();
        },
      ),
    );
  }
}

class _LodgingCardSkeleton extends StatelessWidget {
  const _LodgingCardSkeleton();
  @override
  Widget build(BuildContext context) => const BrowseCardSkeleton();
}

class _LodgingList extends ConsumerWidget {
  const _LodgingList({required this.state});

  final LodgingListState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (state.isLoading && state.items.isEmpty) {
      return const _LodgingFeedSkeletonSliver();
    }

    if (state.error != null && state.items.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: AppErrorView(
          error: state.error!,
          onRetry: () => ref.read(lodgingListProvider.notifier).refresh(),
        ),
      );
    }

    if (state.items.isEmpty) {
      if (state.latitude != null) {
        final label = state.typeFilter != null
            ? _formatTypeLabelSingular(state.typeFilter!)
            : 'Lodging';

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
                  'No $label near you',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Try adjusting the search radius\nor viewing all ${label.toLowerCase()}s.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  onPressed: () {
                    ref
                        .read(lodgingListProvider.notifier)
                        .clearLocationFilter();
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

      final label = state.typeFilter != null
          ? _formatTypeLabelSingular(state.typeFilter!)
          : 'Lodging';

      return SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.hotel_outlined,
                size: 64,
                color: Theme.of(context).disabledColor,
              ),
              const SizedBox(height: 16),
              Text(
                'No $label found',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Theme.of(context).disabledColor,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final showFooter = state.isLoading || state.hasMore;
    final itemCount = state.items.length + (showFooter ? 1 : 0);

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 104),
      sliver: SliverList.separated(
        itemCount: itemCount,
        separatorBuilder: (_, __) => const SizedBox(height: 16),
        itemBuilder: (context, index) {
          if (index >= state.items.length) {
            if (state.isLoading) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            // Has more but not currently loading; keep space for the FAB.
            return const SizedBox(height: 72);
          }

          final lodging = state.items[index];
          return LodgingCard(key: ValueKey(lodging.id), lodging: lodging);
        },
      ),
    );
  }
}

class _LodgingFiltersBottomSheet extends StatefulWidget {
  final LodgingListState initialState;
  final void Function(double? minPrice, double? maxPrice, String? currency)
  onApply;

  const _LodgingFiltersBottomSheet({
    required this.initialState,
    required this.onApply,
  });

  @override
  State<_LodgingFiltersBottomSheet> createState() =>
      _LodgingFiltersBottomSheetState();
}

class _LodgingFiltersBottomSheetState
    extends State<_LodgingFiltersBottomSheet> {
  final TextEditingController _minPriceController = TextEditingController();
  final TextEditingController _maxPriceController = TextEditingController();
  String _selectedCurrency = 'UGX';

  @override
  void initState() {
    super.initState();
    if (widget.initialState.minPrice != null) {
      _minPriceController.text = widget.initialState.minPrice.toString();
    }
    if (widget.initialState.maxPrice != null) {
      _maxPriceController.text = widget.initialState.maxPrice.toString();
    }
    _selectedCurrency = widget.initialState.currency ?? 'UGX';
  }

  @override
  void dispose() {
    _minPriceController.dispose();
    _maxPriceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Price Range (per night)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'UGX', label: Text('UGX')),
                    ButtonSegment(value: 'USD', label: Text('USD')),
                  ],
                  selected: {_selectedCurrency},
                  onSelectionChanged: (val) {
                    setState(() {
                      _selectedCurrency = val.first;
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
                      prefixText: _selectedCurrency == 'UGX' ? 'USh ' : '\$ ',
                    ),
                    keyboardType: TextInputType.number,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: TextField(
                    controller: _maxPriceController,
                    decoration: InputDecoration(
                      labelText: 'Max Price',
                      prefixText: _selectedCurrency == 'UGX' ? 'USh ' : '\$ ',
                    ),
                    keyboardType: TextInputType.number,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      _minPriceController.clear();
                      _maxPriceController.clear();
                      widget.onApply(null, null, 'UGX');
                    },
                    child: const Text('Clear Filters'),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      final min = double.tryParse(_minPriceController.text);
                      final max = double.tryParse(_maxPriceController.text);
                      widget.onApply(min, max, _selectedCurrency);
                    },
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
