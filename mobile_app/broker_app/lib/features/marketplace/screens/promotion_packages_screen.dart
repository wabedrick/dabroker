import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../models/marketplace_money.dart';
import 'billing_history_screen.dart';

class PromotionPackagesScreen extends ConsumerStatefulWidget {
  const PromotionPackagesScreen({super.key, required this.propertyId});
  final String propertyId;
  @override
  ConsumerState<PromotionPackagesScreen> createState() =>
      _PromotionPackagesState();
}

class _PromotionPackagesState extends ConsumerState<PromotionPackagesScreen> {
  late Future<Map<String, dynamic>> _catalog;
  final Map<String, String> _keys = {};
  bool _busy = false;
  DateTime? _start;
  @override
  void initState() {
    super.initState();
    _catalog = _load();
  }

  Future<Map<String, dynamic>> _load() async {
    final response = await ref
        .read(dioClientProvider)
        .dio
        .get('/marketplace/properties/${widget.propertyId}/promotion-catalog');
    return Map<String, dynamic>.from(response.data['data'] as Map);
  }

  Future<void> _schedule() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 89)),
      initialDate: _start ?? now,
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_start ?? now),
    );
    if (time == null || !mounted) return;
    setState(
      () => _start = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      ),
    );
  }

  Future<void> _checkout(String package) async {
    if (_busy) return;
    setState(() => _busy = true);
    final selection = '$package/${_start?.toUtc().toIso8601String()}';
    try {
      await ref
          .read(dioClientProvider)
          .dio
          .post(
            '/marketplace/properties/${widget.propertyId}/promotion-checkouts',
            data: {
              'package': package,
              'idempotency_key': _keys.putIfAbsent(
                selection,
                () => const Uuid().v4(),
              ),
              if (_start != null)
                'starts_at': _start!.toUtc().toIso8601String(),
            },
          );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const BillingHistoryScreen()),
      );
    } on DioException catch (error) {
      if (!mounted) return;
      final data = error.response?.data;
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.error(
          content: Text(
            data is Map && data['message'] is String
                ? data['message'] as String
                : 'Could not prepare promotion. Retry with the same selection.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Promotion packages')),
    body: FutureBuilder<Map<String, dynamic>>(
      future: _catalog,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting)
          return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError)
          return Center(
            child: AppNotice.error(
              message: "Could not load packages.",
              actionLabel: 'Retry',
              onAction: () => setState(() {
                _catalog = _load();
              }),
            ),
          );
        final data = snapshot.data!;
        final country = Map<String, dynamic>.from(data['country'] as Map);
        final offers = data['offers'] as List;
        final sandbox =
            kDebugMode && data['sandbox_checkout_available'] == true;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Optional visibility for approved, available properties. Promotions do not guarantee enquiries, rentals or sales.',
            ),
            if (sandbox)
              const Text(
                'DEVELOPMENT TEST — no real payment is collected. Activation requires server verification.',
              )
            else
              const Text('Purchases are not currently available.'),
            if (sandbox) ...[
              TextButton(
                onPressed: _busy ? null : _schedule,
                child: Text(
                  _start == null
                      ? 'Start now · choose a later time'
                      : 'Start: ${_start!.toLocal()}',
                ),
              ),
              if (_start != null)
                TextButton(
                  onPressed: _busy ? null : () => setState(() => _start = null),
                  child: const Text('Start now'),
                ),
            ],
            if (_busy) const LinearProgressIndicator(),
            if (offers.isEmpty)
              const Text(
                'No promotion packages are available in this country.',
              ),
            for (final offer in offers)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        offer['name'] as String,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        '${MarketplaceMoney(minorUnits: BigInt.parse("${offer['price_minor']}"), currency: country['currency'] as String, decimals: country['currency_decimals'] as int?).formatted} · ${offer['terms']['duration_days']} days',
                      ),
                      Text(
                        'Placement: ${offer['terms']['placement']} · labelled Sponsored or Featured',
                      ),
                      if (sandbox)
                        FilledButton(
                          onPressed: _busy
                              ? null
                              : () => _checkout(offer['code'] as String),
                          child: const Text('Prepare test checkout'),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}
