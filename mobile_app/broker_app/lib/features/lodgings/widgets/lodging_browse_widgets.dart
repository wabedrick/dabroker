import 'package:broker_app/core/validation/browse_price_range.dart';
import 'package:broker_app/core/providers/location_provider.dart';
import 'package:broker_app/core/widgets/app_error_view.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/widgets/browse_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/lodging_browse_filters.dart';
import '../providers/lodging_list_provider.dart';
import 'lodging_card.dart';

/// Lodging type chips under the search bar.
class LodgingFilterTabs extends StatelessWidget {
  const LodgingFilterTabs({
    super.key,
    required this.selectedType,
    required this.onFilterSelected,
  });
  final String? selectedType;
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

/// Says the list is limited to a place, with a button to drop it.
class LodgingAreaBanner extends StatelessWidget {
  const LodgingAreaBanner({
    super.key,
    required this.filters,
    required this.onClear,
  });

  final LodgingBrowseFilters filters;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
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
              filters.areaBanner,
              style: TextStyle(
                color: colorScheme.onPrimaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            onPressed: onClear,
            icon: Icon(
              Icons.close_rounded,
              size: 18,
              color: colorScheme.onPrimaryContainer,
            ),
            tooltip: 'Clear location filter',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          ),
        ],
      ),
    );
  }
}

/// Skeletons, errors, empty states, then the cards with a footer loader or
/// retry while more pages load.
class LodgingFeedSliver extends ConsumerWidget {
  const LodgingFeedSliver({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(lodgingListProvider);
    if ((state.isLoading || state.isRefreshing) && state.items.isEmpty) {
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
        final label = state.browseFilters.emptyLabel;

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

      final label = state.browseFilters.emptyLabel;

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

    final showFooter = state.isLoading || state.hasMore || state.error != null;
    final itemCount = state.items.length + (showFooter ? 1 : 0);
    final indexById = {
      for (var index = 0; index < state.items.length; index++)
        state.items[index].id: index,
    };

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 104),
      sliver: SliverList.separated(
        itemCount: itemCount,
        findItemIndexCallback: (key) =>
            key is ValueKey<String> ? indexById[key.value] : null,
        separatorBuilder: (_, __) => const SizedBox(height: 16),
        itemBuilder: (context, index) {
          if (index >= state.items.length) {
            if (state.error != null) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  children: [
                    AppNotice.error(message: state.error!),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () =>
                          ref.read(lodgingListProvider.notifier).retry(),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry loading stays'),
                    ),
                  ],
                ),
              );
            }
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

/// Nightly price range and currency.
class LodgingPriceFiltersSheet extends StatefulWidget {
  final LodgingBrowseFilters initialState;
  final void Function(double? minPrice, double? maxPrice, String? currency)
  onApply;

  const LodgingPriceFiltersSheet({
    super.key,
    required this.initialState,
    required this.onApply,
  });

  @override
  State<LodgingPriceFiltersSheet> createState() =>
      _LodgingPriceFiltersSheetState();
}

class _LodgingPriceFiltersSheetState extends State<LodgingPriceFiltersSheet> {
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
    widget.onApply(price.minimum, price.maximum, _selectedCurrency);
  }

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
                  tooltip: 'Close',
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
                      prefixText: _selectedCurrency == 'UGX' ? 'USh ' : '\$ ',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: _clearPriceError,
                  ),
                ),
              ],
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
                        _minPriceController.clear();
                        _maxPriceController.clear();
                        _selectedCurrency = 'UGX';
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
