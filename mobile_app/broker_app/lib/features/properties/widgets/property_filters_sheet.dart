import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/validation/browse_price_range.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/property_amenities.dart';
import '../models/property_browse_filters.dart';
import '../models/property_query_params.dart';

/// Type, sort, price range and amenity filters for property browsing.
class PropertyFiltersSheet extends StatefulWidget {
  final PropertyQueryParams initialParams;
  final ValueChanged<PropertyQueryParams> onApply;

  const PropertyFiltersSheet({
    super.key,
    required this.initialParams,
    required this.onApply,
  });

  @override
  State<PropertyFiltersSheet> createState() => _PropertyFiltersSheetState();
}

class _PropertyFiltersSheetState extends State<PropertyFiltersSheet> {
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

  void _toggleAmenity(String amenity) =>
      setState(() => _params = _params.toggleAmenity(amenity));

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
                  tooltip: 'Close',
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
                for (final entry in PropertyBrowseFilters.types.entries)
                  ChoiceChip(
                    label: Text(entry.value),
                    selected: (_params.type ?? '') == entry.key,
                    onSelected: (_) =>
                        setState(() => _params = _params.withType(entry.key)),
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
                context.go(AppRoutes.auctions);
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
                        _params = _params.withoutFilters();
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
