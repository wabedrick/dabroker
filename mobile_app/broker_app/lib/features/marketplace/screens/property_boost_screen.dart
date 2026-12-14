import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/features/properties/providers/property_list_provider.dart';
import 'package:intl/intl.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'promotion_packages_screen.dart';

class PropertyBoostScreen extends ConsumerStatefulWidget {
  const PropertyBoostScreen({super.key, required this.propertyId});
  final String propertyId;
  @override
  ConsumerState<PropertyBoostScreen> createState() =>
      _PropertyBoostScreenState();
}

class _PropertyBoostScreenState extends ConsumerState<PropertyBoostScreen> {
  late Future<List<dynamic>> _history;
  late Future<Map<String, dynamic>> _catalog;
  int _page = 1, _lastPage = 1;
  final List<dynamic> _items = [];
  String _key = const Uuid().v4();
  DateTime? _start;
  bool _busy = false;
  bool _reserved = false;

  @override
  void initState() {
    super.initState();
    _history = _load();
    _catalog = _loadCatalog();
  }

  Future<Map<String, dynamic>> _loadCatalog() async {
    final response = await ref
        .read(dioClientProvider)
        .dio
        .get('/marketplace/properties/${widget.propertyId}/promotion-catalog');
    return Map<String, dynamic>.from(response.data['data'] as Map);
  }

  Future<List<dynamic>> _load({bool more = false}) async {
    final next = more ? _page + 1 : 1;
    final response = await ref
        .read(dioClientProvider)
        .dio
        .get(
          '/marketplace/promotions',
          queryParameters: {'property': widget.propertyId, 'page': next},
        );
    if (!more) _items.clear();
    for (final item in response.data['data'] as List) {
      if (!_items.any((old) => old['public_id'] == item['public_id'])) {
        _items.add(item);
      }
    }
    _page = next;
    _lastPage = _number(response.data['last_page']).toInt();
    return List.of(_items);
  }

  num _number(dynamic value) =>
      value is num ? value : num.tryParse(value?.toString() ?? '') ?? 0;
  String _date(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    return date == null
        ? '—'
        : DateFormat('d MMM y, HH:mm').format(date.toLocal());
  }

  Future<void> _schedule(Map boost) async {
    final now = DateTime.now();
    var last =
        DateTime.tryParse(
          boost['resets_at']?.toString() ?? '',
        )?.toLocal().subtract(const Duration(minutes: 1)) ??
        DateTime(now.year, now.month + 1, 0, 23, 59);
    final ends =
        DateTime.tryParse(boost['subscription_ends_at']?.toString() ?? '')
            ?.toLocal()
            .subtract(Duration(days: _number(boost['duration_days']).toInt()));
    if (ends != null && ends.isBefore(last)) last = ends;
    if (last.isBefore(now)) return;
    final date = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: last,
      initialDate:
          _start == null || _start!.isBefore(now) || _start!.isAfter(last)
          ? now
          : _start!,
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_start ?? now),
    );
    if (time == null || !mounted) return;
    final selected = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (selected.isBefore(now) || selected.isAfter(last)) {
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.warning(
          content: const Text(
            'Choose a future time within your plan period and this month’s allowance.',
          ),
        ),
      );
      return;
    }
    setState(() {
      _start = selected;
      _key = const Uuid().v4();
      _reserved = false;
    });
  }

  Future<void> _reserve() async {
    if (_busy || _reserved) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(dioClientProvider)
          .dio
          .post(
            '/marketplace/properties/${widget.propertyId}/included-boost',
            data: {
              'idempotency_key': _key,
              if (_start != null)
                'starts_at': _start!.toUtc().toIso8601String(),
            },
          );
      if (!mounted) return;
      setState(() {
        _reserved = true;
        _history = _load();
        _catalog = _loadCatalog();
      });
      refreshCachedPropertyResults(ref);
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.success(
          content: const Text(
            'Included boost reserved. No payment was charged.',
          ),
        ),
      );
    } on DioException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.error(
          content: Text(ApiErrorHandler.getErrorMessage(error)),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Promote property')),
    body: FutureBuilder<Map<String, dynamic>>(
      future: _catalog,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(ApiErrorHandler.getErrorMessage(snapshot.error!)),
                  TextButton(
                    onPressed: () => setState(() {
                      _catalog = _loadCatalog();
                    }),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          );
        }
        final data = snapshot.data!;
        final boost = data['included_boost'] as Map? ?? {};
        final canReserve = boost['can_reserve'] == true;
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Icon(
              Icons.trending_up_rounded,
              size: 40,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              'Give your property more visibility',
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (data['property'] is Map)
              Text(
                data['property']['title'].toString(),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            const SizedBox(height: 12),
            const Text(
              'Search promotions appear first in matching default results, followed by subscribed owners. Category, location and budget filters always apply; price and distance sorts keep their order.',
            ),
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Included search boost',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    if (boost['plan_name'] != null)
                      Text(boost['plan_name'].toString()),
                    Text(
                      '${_number(boost['remaining'])} of ${_number(boost['allowance'])} boosts remaining',
                    ),
                    Text(
                      '${_number(boost['duration_days'])} day boost · allowance resets ${_date(boost['resets_at'])}',
                    ),
                    if (boost['unavailable_reason'] != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(boost['unavailable_reason'].toString()),
                      ),
                  ],
                ),
              ),
            ),
            const Text(
              'Use a standard search boost included with your subscription. Availability and allowance are checked before reservation. No payment is taken.',
            ),
            const Text(
              'Only approved, available and eligible properties can appear as Sponsored. A boost does not guarantee enquiries or a sale.',
            ),
            TextButton(
              onPressed: _busy || !canReserve ? null : () => _schedule(boost),
              child: Text(
                _start == null
                    ? 'Start now · choose a later time'
                    : 'Start: ${_date(_start!.toIso8601String())}',
              ),
            ),
            if (_start != null)
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _start = null;
                        _key = const Uuid().v4();
                        _reserved = false;
                      }),
                child: const Text('Start now'),
              ),
            FilledButton(
              onPressed: _busy || _reserved || !canReserve ? null : _reserve,
              child: Text(
                _reserved
                    ? 'Boost reserved'
                    : _busy
                    ? 'Reserving…'
                    : 'Use included boost',
              ),
            ),
            if (_busy) const LinearProgressIndicator(),
            const SizedBox(height: 20),
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => PromotionPackagesScreen(
                          propertyId: widget.propertyId,
                        ),
                      ),
                    ),
              child: const Text('View promotion packages'),
            ),
            const Text('Recent promotion history'),
            const Text(
              'Impressions count sponsored search results delivered by the server. Views and enquiries count activity during the promotion, not unique visitors or confirmed advertising conversions.',
            ),
            FutureBuilder<List<dynamic>>(
              future: _history,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const LinearProgressIndicator();
                }
                if (snapshot.hasError) {
                  return AppNotice.error(
                    message: "Could not load promotions.",
                    actionLabel: 'Retry',
                    onAction: () => setState(() {
                      _history = _load();
                    }),
                  );
                }
                final items = snapshot.data ?? [];
                if (items.isEmpty) return const Text('No promotions yet.');
                return Column(
                  children: [
                    for (final item in items)
                      ListTile(
                        title: Text(item['state'] as String),
                        subtitle: Text(
                          '${_date(item['starts_at'])} — ${_date(item['ends_at'])}\nImpressions: ${_number(item['impressions'])} · Views: ${_number(item['views'])} · Enquiries: ${_number(item['enquiries'])}',
                        ),
                      ),
                    if (_page < _lastPage)
                      TextButton(
                        onPressed:
                            snapshot.connectionState == ConnectionState.waiting
                            ? null
                            : () => setState(() {
                                _history = _load(more: true);
                              }),
                        child: const Text('Load more promotions'),
                      ),
                  ],
                );
              },
            ),
          ],
        );
      },
    ),
  );
}
