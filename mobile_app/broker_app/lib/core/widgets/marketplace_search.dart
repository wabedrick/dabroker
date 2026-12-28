import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import '../providers/searched_place_provider.dart';
import '../maps/map_support.dart' show validMapCoordinates;

/// The search draft is committed only when the user confirms the sheet.
class MarketplaceSearchSelection {
  const MarketplaceSearchSelection({
    this.query = '',
    this.latitude,
    this.longitude,
    this.category,
    this.checkIn,
    this.checkOut,
    this.guests = 1,
  });
  final String query;
  final double? latitude;
  final double? longitude;
  final String? category;
  final DateTime? checkIn;
  final DateTime? checkOut;
  final int guests;

  /// What lists call the point searched for.
  SearchedPlace get place =>
      SearchedPlace(label: query, latitude: latitude, longitude: longitude);
}

class MarketplaceSearchBar extends StatelessWidget {
  static int _summaryLines(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(14) > 18 ? 2 : 1;

  static double extent(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    return 34 +
        scaler.scale(text.bodyMedium?.fontSize ?? 14) *
            (text.bodyMedium?.height ?? 1.5) +
        scaler.scale(text.bodySmall?.fontSize ?? 12) *
            (text.bodySmall?.height ?? 1.5) *
            _summaryLines(context);
  }

  const MarketplaceSearchBar({
    super.key,
    required this.title,
    required this.summary,
    required this.onSearch,
    required this.onFilters,
    required this.filterTooltip,
    this.filtersActive = false,
    this.onClear,
  });
  final String title;
  final String summary;
  final VoidCallback onSearch;
  final VoidCallback onFilters;
  final VoidCallback? onClear;
  final String filterTooltip;
  final bool filtersActive;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Material(
        color: Theme.of(context).brightness == Brightness.dark
            ? colors.surfaceContainerLow
            : colors.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: colors.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: onSearch,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.search_rounded,
                        color: colors.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              summary,
                              maxLines: _summaryLines(context),
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: colors.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (onClear != null)
              IconButton(
                tooltip: 'Clear search',
                onPressed: onClear,
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
            Container(width: 1, height: 28, color: colors.outlineVariant),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Badge(
                isLabelVisible: filtersActive,
                backgroundColor: colors.primary,
                smallSize: 7,
                child: IconButton(
                  tooltip: filterTooltip,
                  onPressed: onFilters,
                  icon: const Icon(Icons.tune_rounded),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class MarketplaceSearchSheet extends StatefulWidget {
  const MarketplaceSearchSheet({
    super.key,
    required this.initial,
    required this.isStay,
    required this.locate,
    this.onResetFilters,
    this.allowAnyCategory = true,
    this.geocode = locationFromAddress,
  });
  final MarketplaceSearchSelection initial;
  final bool isStay;
  final bool allowAnyCategory;
  final Future<({double latitude, double longitude})?> Function() locate;
  final VoidCallback? onResetFilters;
  final Future<List<Location>> Function(String) geocode;

  @override
  State<MarketplaceSearchSheet> createState() => _MarketplaceSearchSheetState();
}

class _MarketplaceSearchSheetState extends State<MarketplaceSearchSheet> {
  late final TextEditingController _query;
  late String? _category;
  DateTimeRange? _dates;
  late int _guests;
  double? _latitude, _longitude;
  bool _area = false, _busy = false;
  String? _error;
  List<String> _recent = [];
  String get _historyKey =>
      'search_history_${widget.isStay ? 'stays' : 'properties'}';

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _query = TextEditingController(text: initial.query);
    _category = initial.category ?? (widget.allowAnyCategory ? null : 'rent');
    _guests = initial.guests.clamp(1, 1000).toInt();
    if (validMapCoordinates(initial.latitude, initial.longitude)) {
      _latitude = initial.latitude;
      _longitude = initial.longitude;
      _area = initial.query.trim().isNotEmpty;
    }
    if (initial.checkIn != null && initial.checkOut != null) {
      _dates = DateTimeRange(start: initial.checkIn!, end: initial.checkOut!);
    }
    _readHistory();
  }

  Future<void> _readHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted) {
        setState(() => _recent = prefs.getStringList(_historyKey) ?? []);
      }
    } catch (_) {
      /* Search also works when local storage is unavailable. */
    }
  }

  Future<void> _saveHistory(String query, String key) async {
    if (query.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final history = prefs.getStringList(key) ?? [];
      await prefs.setStringList(
        key,
        [
          query,
          ...history.where(
            (value) => value.toLowerCase() != query.toLowerCase(),
          ),
        ].take(5).toList(),
      );
    } catch (_) {
      /* A storage failure must not prevent searching. */
    }
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _changeQuery(String value) {
    // EditableText handles typing; only rebuild the draft when its meaning changes.
    if (_latitude == null && _longitude == null && _error == null) return;
    setState(() {
      _latitude = _longitude = null;
      _error = null;
    });
  }

  Future<void> _nearby() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final position = await widget.locate().timeout(
        const Duration(seconds: 20),
      );
      if (!mounted) return;
      setState(() {
        if (position == null ||
            !validMapCoordinates(position.latitude, position.longitude)) {
          _error =
              'Location is unavailable. Enable location access or enter an area.';
        } else {
          _latitude = position.latitude;
          _longitude = position.longitude;
          _query.clear();
          _area = false;
        }
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not get your location. Try searching by name.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickDates() async {
    final now = DateUtils.dateOnly(DateTime.now());
    final picked = await showDateRangePicker(
      context: context,
      builder: (context, child) {
        final theme = Theme.of(context);
        // Give the selected date range room without overriding text scaling.
        return Theme(
          data: theme.copyWith(
            datePickerTheme: theme.datePickerTheme.copyWith(
              rangePickerHeaderHeadlineStyle: theme.textTheme.labelLarge,
            ),
          ),
          child: child!,
        );
      },
      firstDate: now,
      lastDate: now.add(const Duration(days: 730)),
      initialDateRange: _dates != null && !_dates!.start.isBefore(now)
          ? _dates
          : null,
    );
    if (!mounted || picked == null) return;
    setState(() {
      if (!picked.end.isAfter(picked.start)) {
        _error = 'Choose a checkout date after check-in.';
      } else {
        _dates = picked;
        _error = null;
      }
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    final dates = _dates;
    if (widget.isStay &&
        dates != null &&
        (dates.start.isBefore(DateUtils.dateOnly(DateTime.now())) ||
            !dates.end.isAfter(dates.start))) {
      setState(
        () => _error =
            'Choose check-in today or later, with checkout after check-in.',
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final query = _query.text.trim();
    if (_area && query.isNotEmpty && _latitude == null) {
      try {
        final places = await widget
            .geocode(query)
            .timeout(const Duration(seconds: 10));
        if (!mounted) return;
        final place = places
            .where(
              (place) => validMapCoordinates(place.latitude, place.longitude),
            )
            .firstOrNull;
        if (place == null) throw StateError('No valid location');
        _latitude = place.latitude;
        _longitude = place.longitude;
      } catch (_) {
        if (mounted) {
          setState(() {
            _busy = false;
            _error =
                'Area not found. Choose Name or keyword to search for this text instead.';
          });
        }
        return;
      }
    }
    if (!mounted) return;
    final historyKey = _historyKey;
    Navigator.pop(
      context,
      MarketplaceSearchSelection(
        query: query,
        latitude: _latitude,
        longitude: _longitude,
        category: _category,
        checkIn: _dates?.start,
        checkOut: _dates?.end,
        guests: _guests,
      ),
    );
    unawaited(_saveHistory(query, historyKey));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dates = _dates;
    return PopScope(
      // Dismissal cancels the draft; mounted checks discard late lookup results.
      canPop: true,
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.isStay
                            ? 'Find your next stay'
                            : 'Find your next property',
                        style: theme.textTheme.headlineSmall,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close search',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  widget.isStay
                      ? 'A place to unwind, your way.'
                      : 'A place for your next chapter.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _query,
                  enabled: !_busy,
                  onChanged: _changeQuery,
                  onSubmitted: (_) => _submit(),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    labelText: 'Destination',
                    hintText: widget.isStay
                        ? 'City, area or lodging name'
                        : 'Area, landmark or property',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: IconButton(
                      tooltip: 'Clear destination',
                      onPressed: _busy
                          ? null
                          : () {
                              _query.clear();
                              _changeQuery('');
                            },
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    ChoiceChip(
                      label: const Text('Name or keyword'),
                      selected: !_area && _latitude == null,
                      onSelected: _busy
                          ? null
                          : (_) => setState(() {
                              _area = false;
                              _latitude = _longitude = null;
                              _error = null;
                            }),
                    ),
                    ChoiceChip(
                      label: const Text('Search an area'),
                      selected: _area,
                      onSelected: _busy
                          ? null
                          : (_) => setState(() {
                              _area = true;
                              _latitude = _longitude = null;
                              _error = null;
                            }),
                    ),
                  ],
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _busy ? null : _nearby,
                    icon: const Icon(Icons.my_location_rounded),
                    label: Text(
                      _latitude != null
                          ? 'Nearby search selected · 50 km'
                          : 'Use my location',
                    ),
                  ),
                ),
                if (_recent.isNotEmpty) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Recent searches',
                          style: theme.textTheme.labelLarge,
                        ),
                      ),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () async {
                                try {
                                  final prefs =
                                      await SharedPreferences.getInstance();
                                  await prefs.remove(_historyKey);
                                } catch (_) {}
                                if (mounted) setState(() => _recent = []);
                              },
                        child: const Text('Clear history'),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: _recent
                        .map(
                          (query) => ActionChip(
                            avatar: const Icon(Icons.history_rounded, size: 18),
                            label: Text(
                              query,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onPressed: _busy
                                ? null
                                : () {
                                    _query.text = query;
                                    _changeQuery(query);
                                  },
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 16),
                ],
                if (!widget.isStay) ...[
                  Text('Looking to', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final entry in {
                        if (widget.allowAnyCategory) '': 'Buy or rent',
                        'sale': 'Buy',
                        'rent': 'Rent',
                      }.entries)
                        ChoiceChip(
                          label: Text(entry.value),
                          selected: (_category ?? '') == entry.key,
                          onSelected: _busy
                              ? null
                              : (_) => setState(
                                  () => _category = entry.key.isEmpty
                                      ? null
                                      : entry.key,
                                ),
                        ),
                    ],
                  ),
                ] else ...[
                  const Divider(height: 24),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.calendar_month_outlined),
                    title: const Text('Dates'),
                    subtitle: Text(
                      dates == null
                          ? 'Any dates'
                          : '${DateFormat('MMM d, y').format(dates.start)} – ${DateFormat('MMM d, y').format(dates.end)}',
                    ),
                    onTap: _busy ? null : _pickDates,
                    trailing: dates == null
                        ? const Icon(Icons.chevron_right)
                        : IconButton(
                            tooltip: 'Clear dates',
                            onPressed: _busy
                                ? null
                                : () => setState(() => _dates = null),
                            icon: const Icon(Icons.close),
                          ),
                  ),
                  const Divider(height: 24),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 16,
                    children: [
                      Text('Guests', style: theme.textTheme.titleMedium),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Fewer guests',
                            onPressed: !_busy && _guests > 1
                                ? () => setState(() => _guests--)
                                : null,
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                          Text('$_guests', style: theme.textTheme.titleMedium),
                          IconButton(
                            tooltip: 'More guests',
                            onPressed: !_busy && _guests < 1000
                                ? () => setState(() => _guests++)
                                : null,
                            icon: const Icon(Icons.add_circle_outline),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      _error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _busy ? null : _submit,
                  icon: _busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.search_rounded),
                  label: Text(
                    _busy
                        ? 'Searching…'
                        : widget.isStay
                        ? 'Search stays'
                        : 'Search properties',
                  ),
                ),
                if (widget.onResetFilters != null)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () {
                            Navigator.pop(context);
                            widget.onResetFilters!();
                          },
                    child: const Text('Reset search and filters'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
