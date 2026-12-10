import 'package:broker_app/core/providers/app_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';
import 'subscriptions_screen.dart';
import 'billing_history_screen.dart';
import 'listing_selection_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'organizations_screen.dart';
import 'owner_statistics_screen.dart';

class MarketplaceCatalogScreen extends ConsumerStatefulWidget {
  const MarketplaceCatalogScreen({super.key});

  @override
  ConsumerState<MarketplaceCatalogScreen> createState() =>
      _MarketplaceCatalogScreenState();
}

class _MarketplaceCatalogScreenState
    extends ConsumerState<MarketplaceCatalogScreen> {
  late Future<Map<String, dynamic>> _catalog;
  List<dynamic> _countries = [];
  String? _countryCode;
  bool _startingTrial = false;
  final Map<String, String> _checkoutKeys = {};
  ListingOrganization? _billingOrganization;

  Future<void> _checkout(String plan, String interval) async {
    if (_startingTrial) return;
    final key = '$_countryCode/$plan/$interval/${_billingOrganization?.id}';
    setState(() => _startingTrial = true);
    try {
      await ref.read(dioClientProvider).dio.post('/marketplace/subscription-checkouts', data: {
        'country': _countryCode, 'plan': plan, 'interval': interval,
        if (_billingOrganization != null) 'organization': _billingOrganization!.id,
        'idempotency_key': _checkoutKeys.putIfAbsent(key, () => const Uuid().v4()),
      });
      _checkoutKeys.remove(key);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BillingHistoryScreen()));
    } on DioException catch (error) {
      if (!mounted) return;
      final data = error.response?.data;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(data is Map && data['message'] is String ? data['message'] as String : 'Could not prepare checkout. Retry.')));
    } finally { if (mounted) setState(() => _startingTrial = false); }
  }

  Future<void> _trial(String plan) async {
    if (_startingTrial) return;
    setState(() => _startingTrial = true);
    try {
      await ref.read(dioClientProvider).dio.post('/marketplace/subscriptions/trial', data: {'country': _countryCode, 'plan': plan});
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SubscriptionsScreen()));
    } on DioException catch (error) {
      if (!mounted) return;
      final data = error.response?.data;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        data is Map && data['message'] is String ? data['message'] as String : 'Could not start trial. Retry.')));
    } finally { if (mounted) setState(() => _startingTrial = false); }
  }

  @override
  void initState() {
    super.initState();
    _catalog = _load();
  }

  Future<Map<String, dynamic>> _load() async {
    final dio = ref.read(dioClientProvider).dio;
    if (_countryCode == null) {
      final markets = await dio.get<Map<String, dynamic>>('/marketplace/countries');
      _countries = markets.data?['data'] as List<dynamic>? ?? [];
      if (_countries.isEmpty) return {'country': <String, dynamic>{}, 'offers': []};
      _countryCode = _countries.first['code'] as String;
    }
    final response = await dio.get<Map<String, dynamic>>('/marketplace/catalog/$_countryCode');
    return Map<String, dynamic>.from(response.data!['data'] as Map);
  }

  String _price(int amount, int decimals, String currency) {
    final digits = amount.toString().padLeft(decimals + 1, '0');
    if (decimals == 0) return '$currency $digits';
    final point = digits.length - decimals;
    return '$currency ${digits.substring(0, point)}.${digits.substring(point)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Owner plans and promotions')),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _catalog,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return Center(child: TextButton(
              onPressed: () => setState(() { _catalog = _load(); }),
              child: const Text('Could not load offers. Retry'),
            ));
          }

          final catalog = snapshot.data!;
          final country = catalog['country'] as Map;
          final offers = catalog['offers'] as List;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SubscriptionsScreen())),
                child: const Text('My subscriptions')),
              if (kDebugMode && catalog['sandbox_checkout_available'] == true) ListTile(
                title: const Text('Subscription account'), subtitle: Text(_billingOrganization?.name ?? 'Personal account'),
                trailing: _billingOrganization == null ? null : IconButton(onPressed: _startingTrial ? null : () => setState(() => _billingOrganization = null), icon: const Icon(Icons.clear)),
                onTap: _startingTrial ? null : () async {
                  final organization = await Navigator.of(context).push<ListingOrganization>(MaterialPageRoute(builder: (_) => const OrganizationsScreen(selectOwner: true, representativeOnly: true)));
                  if (mounted && organization != null) setState(() => _billingOrganization = organization);
                }),
              if (_countryCode != null) TextButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ListingSelectionScreen(country: _countryCode!))), child: const Text('Choose active listings')),
              if (_countries.length > 1)
                DropdownButton<String>(
                  value: _countryCode,
                  items: _countries.map((market) => DropdownMenuItem<String>(
                    value: market['code'] as String,
                    child: Text(market['name'] as String),
                  )).toList(),
                  onChanged: (value) => setState(() {
                    _countryCode = value;
                    _catalog = _load();
                  }),
                ),
              if (offers.isEmpty) const Text('No offers available.'),
              if (_countryCode != null && _billingOrganization == null)
                TextButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => OwnerStatisticsScreen(country: _countryCode!))), child: const Text('View listing statistics')),
              if (catalog['checkout_available'] != true)
                const Text('Paid checkout is currently unavailable. Searching, contacting owners, and basic verification remain free.'),
              for (final offer in offers) ...[
                Card(child: ListTile(
                  title: Text(offer['name'] as String),
                  subtitle: Text(switch (offer['kind']) {
                    'owner_plan' => '${offer['terms']['active_listings']} active listings · monthly plan',
                    'property_promotion' => '${offer['terms']['duration_days']} days',
                    _ => 'Professional plan',
                  }),
                  trailing: Text(_price((offer['effective_price_minor'] ?? offer['price_minor']) as int,
                    country['currency_decimals'] as int, country['currency_symbol'] as String)),
                )),
                if (kDebugMode && catalog['sandbox_checkout_available'] == true && offer['kind'] == 'owner_plan' && ((offer['effective_price_minor'] ?? offer['price_minor']) as int) > 0) ...[
                  TextButton(onPressed: _startingTrial ? null : () => _checkout(offer['code'] as String, 'monthly'), child: const Text('Development monthly checkout · no real charge')),
                  if (offer['annual_price_minor'] != null) TextButton(onPressed: _startingTrial ? null : () => _checkout(offer['code'] as String, 'annual'), child: Text('Development annual checkout · ${_price((offer['effective_annual_price_minor'] ?? offer['annual_price_minor']) as int, country['currency_decimals'] as int, country['currency_symbol'] as String)} · no real charge')),
                ],
                if (_billingOrganization == null && offer['kind'] == 'owner_plan' && ((offer['terms']['trial_days'] as int?) ?? 0) > 0 &&
                    (catalog['configured_features'] as Map?)?['subscription_purchases'] == true)
                  TextButton(onPressed: _startingTrial ? null : () => _trial(offer['code'] as String),
                    child: Text('Start ${offer['terms']['trial_days']}-day free trial · no automatic charge')),
              ],
            ],
          );
        },
      ),
    );
  }
}
