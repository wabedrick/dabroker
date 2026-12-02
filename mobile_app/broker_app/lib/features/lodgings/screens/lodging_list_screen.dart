import 'dart:ui';
import 'package:broker_app/core/utils/image_helper.dart';
import 'package:broker_app/core/utils/money_format.dart';
import 'package:flutter/services.dart';
import 'package:broker_app/core/widgets/shimmer_loading.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/lodgings/providers/lodging_list_provider.dart';
import 'package:broker_app/features/lodgings/screens/add_lodging_screen.dart';
import 'package:broker_app/features/lodgings/screens/lodging_detail_screen.dart';
import 'package:broker_app/features/lodgings/screens/lodging_map_screen.dart';
import 'package:broker_app/features/lodgings/widgets/location_search_dialog.dart';
import 'package:broker_app/features/lodgings/widgets/lodging_image_carousel.dart';
import 'package:broker_app/core/providers/location_provider.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/app_error_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:broker_app/core/widgets/airbnb_search_bar.dart';

/// Maps a lodging type key to a user-friendly plural label.
String _formatTypeLabel(String type) {
  switch (type.toLowerCase()) {
    case 'hotel':
    case 'hotels': return 'Hotels';
    case 'hostel':
    case 'hostels': return 'Hostels';
    case 'resort':
    case 'resorts': return 'Resorts';
    case 'lodge':
    case 'lodges': return 'Lodges';
    case 'apartment':
    case 'apartments': return 'Apartments';
    case 'villa':
    case 'villas': return 'Villas';
    case 'guest_house':
    case 'guest_houses':
    case 'guesthouse': return 'Guest Houses';
    case 'campsite':
    case 'campsites': return 'Campsites';
    case 'bnb': return 'B&Bs';
    default: 
      final clean = type.replaceAll('_', ' ').toLowerCase();
      if (clean.isEmpty) return type;
      final capitalized = clean.split(' ').map((word) {
        if (word.isEmpty) return '';
        return '${word[0].toUpperCase()}${word.substring(1)}';
      }).join(' ');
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
          action: (locationState.isServiceDisabled || locationState.isPermissionPermanentlyDenied)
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
      notifier.updateLocationFilter(
        position.latitude,
        position.longitude,
        50, // 50km radius
      );
    }
  }
  void _showFiltersBottomSheet(BuildContext context, LodgingListState currentState) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) {
        return _LodgingFiltersBottomSheet(
          initialState: currentState,
          onApply: (minPrice, maxPrice, currency) {
            ref.read(lodgingListProvider.notifier).updatePriceFilter(minPrice, maxPrice, currency: currency);
            Navigator.pop(context);
          },
        );
      },
    );
  }

  void _showLocationSearch() {
    // Capture the parent's ScaffoldMessenger BEFORE opening dialog,
    // so fallback snackbar still shows after the dialog is popped.
    final messenger = ScaffoldMessenger.of(context);

    showDialog(
      context: context,
      builder: (dialogContext) => LocationSearchDialog(
        onSearch: ({lat, lng, query}) {
          if (lat != null && lng != null) {
            ref
                .read(lodgingListProvider.notifier)
                .updateLocationFilter(lat, lng, 50);
          } else if (query != null) {
            ref.read(lodgingListProvider.notifier).updateSearchQuery(query);
          }
        },
        onFallbackMessage: (msg) {
          // Show snackbar on the parent scaffold, safe after dialog pop
          messenger.showSnackBar(
            SnackBar(
              content: Text(msg),
              duration: const Duration(seconds: 4),
              behavior: SnackBarBehavior.floating,
            ),
          );
        },
      ),
    );
  }

  Future<void> _showDatePicker() async {
    final currentState = ref.read(lodgingListProvider);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: currentState.checkIn != null && currentState.checkOut != null
          ? DateTimeRange(start: currentState.checkIn!, end: currentState.checkOut!)
          : null,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            appBarTheme: AppBarTheme(
              backgroundColor: Theme.of(context).colorScheme.surface,
              iconTheme: IconThemeData(color: Theme.of(context).colorScheme.onSurface),
              titleTextStyle: Theme.of(context).textTheme.titleLarge?.copyWith(color: Theme.of(context).colorScheme.onSurface),
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      ref.read(lodgingListProvider.notifier).updateDateFilter(
            picked.start,
            picked.end,
            currentState.guests,
          );
    }
  }

  void _showGuestPicker() {
    final currentState = ref.read(lodgingListProvider);
    int tempGuests = currentState.guests;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Who\'s coming?', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Guests', style: Theme.of(context).textTheme.titleMedium),
                          Text('Ages 13 or above', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                        ],
                      ),
                      Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.remove_circle_outline),
                            onPressed: tempGuests > 1 ? () => setState(() => tempGuests--) : null,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            iconSize: 32,
                          ),
                          const SizedBox(width: 8),
                          Text('$tempGuests', style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(Icons.add_circle_outline),
                            onPressed: () => setState(() => tempGuests++),
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            iconSize: 32,
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        ref.read(lodgingListProvider.notifier).updateDateFilter(
                              currentState.checkIn,
                              currentState.checkOut,
                              tempGuests,
                            );
                        Navigator.pop(context);
                      },
                      child: const Text('Apply'),
                    ),
                  ),
                ],
              ),
            );
          }
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(lodgingListProvider, (previous, next) {
      if (next.error != null && next.error != previous?.error) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(next.error!)));
      }
    });

    final state = ref.watch(lodgingListProvider);
    final authState = ref.watch(authStateProvider);
    final user = authState.user;

    final header = _LodgingsHeaderModel.from(state: state);
    final colorScheme = Theme.of(context).colorScheme;
    final hasMappableLodgings = state.items.any(
      (l) => l.latitude != null && l.longitude != null,
    );

    final canCreate =
        user != null &&
        (user.roles.contains('host') ||
            user.roles.contains('seller') ||
            user.roles.contains('owner') ||
            user.roles.contains('admin') ||
            user.roles.contains('super_admin'));

    final hasFilter = state.searchQuery != null ||
        state.latitude != null ||
        state.longitude != null ||
        state.typeFilter != null;

    return PopScope(
      // When a filter is active, back clears it instead of navigating away
      canPop: !hasFilter,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && hasFilter) {
          ref.read(lodgingListProvider.notifier).clearLocationFilter();
          ref.read(lodgingListProvider.notifier).updateSearchQuery('');
          ref.read(lodgingListProvider.notifier).updateTypeFilter(null);
        }
      },
      child: Scaffold(
      floatingActionButton: hasMappableLodgings
          ? FloatingActionButton.extended(
              heroTag: 'lodging_map_fab',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const LodgingMapScreen()),
                );
              },
              label: const Text('Map'),
              icon: const Icon(Icons.map),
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
              pinned: true,
              titleSpacing: 16,
              title: _LodgingsHeaderTitle(
                model: header,
              ),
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
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              state.latitude != null
                                  ? Icons.location_on
                                  : Icons.location_on_outlined,
                              color: state.latitude != null ? colorScheme.primary : null,
                            ),
                      tooltip: state.latitude != null ? 'Clear location' : 'Near me',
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
                        child: Text('Newest (Default)'),
                      ),
                      PopupMenuItem(
                        value: 'nearest',
                        enabled: hasLocation,
                        child: Text(
                          'Nearest',
                          style: TextStyle(
                            color: hasLocation
                                ? null
                                : Theme.of(context).colorScheme.onSurfaceVariant,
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
                if (canCreate)
                  IconButton(
                    icon: const Icon(Icons.add),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const AddLodgingScreen()),
                      );
                    },
                  ),
                const SizedBox(width: 8),
              ],
              elevation: 0,
              backgroundColor: Theme.of(context).scaffoldBackgroundColor.withAlpha(200),
              flexibleSpace: ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                  child: const SizedBox.expand(),
                ),
              ),
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(165),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AirbnbSearchBar(
                      searchQuery: state.searchQuery,
                      locationName: state.latitude != null ? 'Nearby' : null,
                      checkIn: state.checkIn,
                      checkOut: state.checkOut,
                      guests: state.guests,
                      onTapWhere: _showLocationSearch,
                      onTapDates: _showDatePicker,
                      onTapGuests: _showGuestPicker,
                      onTapFilters: () => _showFiltersBottomSheet(context, state),
                    ),
                    _LodgingFilterTabs(
                      selectedType: state.typeFilter,
                      onFilterSelected: (type) {
                        ref.read(lodgingListProvider.notifier).updateTypeFilter(type);
                      },
                    ),
                    const SizedBox(height: 12),
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    ),
                  ],
                ),
              ),
            ),
            if (state.latitude != null || state.north != null)
              SliverToBoxAdapter(
                child: Container(
                  width: double.infinity,
                  color: colorScheme.primaryContainer,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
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
                        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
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

class _LodgingsHeaderModel {
  const _LodgingsHeaderModel({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  static _LodgingsHeaderModel from({required LodgingListState state}) {
    final parts = <String>[];

    if (state.isLoading && state.items.isEmpty) {
      parts.add('Loading…');
    } else {
      final total = state.totalResults;
      if (total != null) {
        parts.add('${state.items.length} of $total results');
      } else {
        parts.add('${state.items.length} results');
      }
    }

    if (state.typeFilter != null && state.typeFilter!.trim().isNotEmpty) {
      parts.add(_formatTypeLabel(state.typeFilter!));
    }

    if (state.searchQuery != null && state.searchQuery!.trim().isNotEmpty) {
      parts.add('“${state.searchQuery!.trim()}”');
    } else if (state.latitude != null) {
      parts.add('Near selected location');
    }

    if (state.sortBy != null) {
      parts.add(_formatSortLabel(state.sortBy!));
    }

    return _LodgingsHeaderModel(title: 'Lodgings', subtitle: parts.join(' • '));
  }

  static String _formatSortLabel(String sortBy) {
    switch (sortBy) {
      case 'nearest':
        return 'Nearest';
      case 'price_asc':
        return 'Price ↑';
      case 'price_desc':
        return 'Price ↓';
      default:
        return 'Sorted';
    }
  }
}

class _LodgingsHeaderTitle extends StatelessWidget {
  const _LodgingsHeaderTitle({required this.model});

  final _LodgingsHeaderModel model;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          model.title,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            fontFamily: 'DM Serif Display',
            fontSize: 28,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          model.subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _LodgingFilterTabs extends StatelessWidget {
  const _LodgingFilterTabs({
    required this.selectedType,
    required this.onFilterSelected,
  });

  final String? selectedType;
  final ValueChanged<String?> onFilterSelected;

  static const _tabs = [
    (label: 'All', value: null, icon: '🌐'),
    (label: 'Hotels', value: 'hotel', icon: '🏨'),
    (label: 'Hostels', value: 'hostel', icon: '🛏️'),
    (label: 'Resorts', value: 'resort', icon: '🌴'),
    (label: 'Lodges', value: 'lodge', icon: '🏕️'),
    (label: 'Apartments', value: 'apartment', icon: '🏢'),
    (label: 'Villas', value: 'villa', icon: '🏡'),
    (label: 'Guesthouses', value: 'guest_house', icon: '🏠'),
    (label: 'Camping', value: 'campsite', icon: '⛺'),
    (label: 'B&B', value: 'bnb', icon: '☕'),
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 72,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _tabs.length,
        separatorBuilder: (_, __) => const SizedBox(width: 16),
        itemBuilder: (context, index) {
          final tab = _tabs[index];
          final isSelected = selectedType == tab.value;
          final color = isSelected
              ? Theme.of(context).colorScheme.onSurface
              : Theme.of(context).colorScheme.onSurfaceVariant;

          return InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              onFilterSelected(tab.value);
            },
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: isSelected ? Theme.of(context).colorScheme.onSurface : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(tab.icon, style: const TextStyle(fontSize: 24)),
                  const SizedBox(height: 4),
                  Text(
                    tab.label,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: color,
                          fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                        ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _LodgingFeedSkeletonSliver extends StatelessWidget {
  const _LodgingFeedSkeletonSliver();

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: const EdgeInsets.all(16),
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
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 4 / 3,
      child: ShimmerLoading(
        width: double.infinity,
        height: double.infinity,
        borderRadius: BorderRadius.circular(20),
      ),
    );
  }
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
                    ref.read(lodgingListProvider.notifier).clearLocationFilter();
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
            ).animate().fade(duration: 400.ms).scaleXY(begin: 0.9, end: 1, curve: Curves.easeOutBack),
          ),
        );
      }

      final label = state.typeFilter != null 
          ? _formatTypeLabelSingular(state.typeFilter!)
          : 'Lodging';

      return SliverFillRemaining(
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
          ).animate().fade(duration: 400.ms).slideY(begin: 0.1, end: 0, curve: Curves.easeOutQuad),
        ),
      );
    }

    final showFooter = state.isLoading || state.hasMore;
    final itemCount = state.items.length + (showFooter ? 1 : 0);

    return SliverPadding(
      padding: const EdgeInsets.all(16),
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
          return _LodgingCard(lodging: lodging)
              .animate(delay: (index * 50).ms)
              .fade(duration: 400.ms)
              .slideY(begin: 0.1, end: 0, curve: Curves.easeOutQuad);
        },
      ),
    );
  }
}

class _LodgingCard extends ConsumerStatefulWidget {
  const _LodgingCard({required this.lodging});

  final Lodging lodging;

  @override
  ConsumerState<_LodgingCard> createState() => _LodgingCardState();
}

class _LodgingCardState extends ConsumerState<_LodgingCard> {
  bool _isFavorite = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final images = widget.lodging.media?.map((e) {
          final url = e.previewUrl ?? e.url;
          return ImageHelper.fixUrl(url);
        }).toList() ?? [];

    final priceText = widget.lodging.pricePerNight != null
        ? formatMoney(widget.lodging.pricePerNight, widget.lodging.currency, fractionDigits: 0)
        : 'Price on request';

    return GestureDetector(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => LodgingDetailScreen(
              lodgingId: widget.lodging.id,
              initialLodging: widget.lodging,
            ),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          // Remove heavy shadows for a cleaner, modern look
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 4 / 3,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Hero(
                      tag: 'lodging_image_${widget.lodging.id}',
                      child: LodgingImageCarousel(images: images, lodgingId: widget.lodging.id, aspectRatio: 4 / 3),
                    ),
                    if (widget.lodging.host?.isSuperhost == true)
                      Positioned(
                        bottom: 12,
                        right: 12,
                        child: IgnorePointer(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white.withAlpha(200),
                                ),
                                child: Text(
                                  'Superhost',
                                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: Colors.black87,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (images.isNotEmpty)
                      Positioned(
                        bottom: 12,
                        left: 12,
                        child: IgnorePointer(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.black.withAlpha(100),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.photo_library, size: 12, color: Colors.white),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${images.length}',
                                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      top: 12,
                      right: 12,
                      child: ClipOval(
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                          child: Container(
                            color: Colors.white.withAlpha(200),
                            child: IconButton(
                              icon: Icon(
                                _isFavorite ? Icons.favorite : Icons.favorite_border,
                                color: _isFavorite ? colorScheme.primary : Colors.black54,
                                size: 20,
                              ),
                              padding: const EdgeInsets.all(6),
                              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                              onPressed: () {
                                setState(() {
                                  _isFavorite = !_isFavorite;
                                });
                                HapticFeedback.lightImpact();
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Hero(
                          tag: 'lodging_title_${widget.lodging.id}',
                          child: Material(
                            color: Colors.transparent,
                            child: Text(
                              '${widget.lodging.city}, ${widget.lodging.country}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (widget.lodging.averageRating > 0) ...[
                        const SizedBox(width: 8),
                        Row(
                          children: [
                            const Icon(Icons.star, size: 14, color: Colors.black87),
                            const SizedBox(width: 4),
                            Text(
                              widget.lodging.averageRating.toStringAsFixed(2),
                              style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 14),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.lodging.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  RichText(
                    text: TextSpan(
                      children: [
                        TextSpan(
                          text: priceText,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        if (widget.lodging.pricePerNight != null)
                          TextSpan(
                            text: ' / night',
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurface,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LodgingFiltersBottomSheet extends StatefulWidget {
  final LodgingListState initialState;
  final void Function(double? minPrice, double? maxPrice, String? currency) onApply;

  const _LodgingFiltersBottomSheet({
    required this.initialState,
    required this.onApply,
  });

  @override
  State<_LodgingFiltersBottomSheet> createState() => _LodgingFiltersBottomSheetState();
}

class _LodgingFiltersBottomSheetState extends State<_LodgingFiltersBottomSheet> {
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Filters', style: Theme.of(context).textTheme.titleLarge),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const Divider(),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Price Range (per night)', style: Theme.of(context).textTheme.titleMedium),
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
                  decoration: InputDecoration(labelText: 'Min Price', prefixText: _selectedCurrency == 'UGX' ? 'USh ' : '\$ '),
                  keyboardType: TextInputType.number,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: TextField(
                  controller: _maxPriceController,
                  decoration: InputDecoration(labelText: 'Max Price', prefixText: _selectedCurrency == 'UGX' ? 'USh ' : '\$ '),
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
    );
  }
}

