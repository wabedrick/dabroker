import 'package:broker_app/features/marketplace/models/listing_organization.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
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
import 'package:intl/intl.dart';
import 'owner_statistics_screen.dart';

class MarketplaceCatalogScreen extends ConsumerStatefulWidget {
  const MarketplaceCatalogScreen({
    super.key,
    this.initialCountry,
    this.initialOrganization,
  });
  final String? initialCountry;
  final ListingOrganization? initialOrganization;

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
      await ref
          .read(dioClientProvider)
          .dio
          .post(
            '/marketplace/subscription-checkouts',
            data: {
              'country': _countryCode,
              'plan': plan,
              'interval': interval,
              if (_billingOrganization != null)
                'organization': _billingOrganization!.id,
              'idempotency_key': _checkoutKeys.putIfAbsent(
                key,
                () => const Uuid().v4(),
              ),
            },
          );
      _checkoutKeys.remove(key);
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
                : 'Could not prepare checkout. Retry.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _startingTrial = false);
    }
  }

  Future<void> _trial(String plan) async {
    if (_startingTrial) return;
    setState(() => _startingTrial = true);
    try {
      await ref
          .read(dioClientProvider)
          .dio
          .post(
            '/marketplace/subscriptions/trial',
            data: {'country': _countryCode, 'plan': plan},
          );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SubscriptionsScreen(
            country: _countryCode ?? 'UG',
            organization: _billingOrganization,
          ),
        ),
      );
    } on DioException catch (error) {
      if (!mounted) return;
      final data = error.response?.data;
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.error(
          content: Text(
            data is Map && data['message'] is String
                ? data['message'] as String
                : 'Could not start trial. Retry.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _startingTrial = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _countryCode = widget.initialCountry;
    _billingOrganization = widget.initialOrganization;
    _catalog = _load();
  }

  Future<Map<String, dynamic>> _load() async {
    final dio = ref.read(dioClientProvider).dio;
    if (_countries.isEmpty) {
      final markets = await dio.get<Map<String, dynamic>>(
        '/marketplace/countries',
      );
      _countries = markets.data?['data'] as List<dynamic>? ?? [];
      if (_countries.isEmpty) {
        return {'country': <String, dynamic>{}, 'offers': []};
      }
      if (!_countries.any((market) => market['code'] == _countryCode)) {
        _countryCode = _countries.first['code'] as String;
      }
    }
    final response = await dio.get<Map<String, dynamic>>(
      '/marketplace/catalog/$_countryCode',
    );
    return Map<String, dynamic>.from(response.data!['data'] as Map);
  }

  String _price(int amount, int decimals, String currency) {
    final digits = amount.toString().padLeft(decimals + 1, '0');
    if (decimals == 0) {
      return '$currency ${NumberFormat.decimalPattern('en').format(amount)}';
    }
    final point = digits.length - decimals;
    return '$currency ${digits.substring(0, point)}.${digits.substring(point)}';
  }

  Widget _offerCard(Map offer, Map country, Map catalog) {
    final terms = offer['terms'] as Map;
    final ownerPlan = offer['kind'] == 'owner_plan';
    final price =
        (offer['effective_price_minor'] ?? offer['price_minor']) as int;
    final features =
        offer['available_features'] as List? ??
        terms['features'] as List? ??
        [];
    final promotionsEnabled =
        (catalog['configured_features'] as Map?)?['included_property_boosts'] ==
        true;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              offer['name'] as String,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              price == 0
                  ? 'Free'
                  : '${_price(price, country['currency_decimals'] as int, country['currency_symbol'] as String)}${ownerPlan ? ' / month' : ''}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            if (ownerPlan) ...[
              if (offer['code'] != 'free-owner')
                const Text('Priority placement in matching search results'),
              Text('${terms['active_listings']} active listings'),
              if ((terms['monthly_boosts'] as int? ?? 0) > 0)
                Text(
                  '${terms['monthly_boosts']} monthly boosts${promotionsEnabled ? '' : ' · available when promotions launch'}',
                ),
              if ((terms['staff_accounts'] as int? ?? 0) > 0)
                Text(
                  "Up to ${terms['staff_accounts']} organization staff accounts",
                ),
              if (features.contains('basic_statistics'))
                const Text('Listing overview'),
              if (features.contains('advanced_statistics'))
                const Text('Enquiry and save statistics'),
            ] else
              Text(
                offer['kind'] == 'property_promotion'
                    ? '${terms['duration_days']} days'
                    : 'Professional plan',
              ),
          ],
        ),
      ),
    );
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
            return Center(
              child: AppNotice.error(
                message: "Could not load offers.",
                actionLabel: 'Retry',
                onAction: () => setState(() {
                  _catalog = _load();
                }),
              ),
            );
          }

          final catalog = snapshot.data!;
          final country = catalog['country'] as Map;
          final offers = catalog['offers'] as List;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SubscriptionsScreen(
                      country: _countryCode ?? 'UG',
                      organization: _billingOrganization,
                    ),
                  ),
                ),
                child: const Text('My plan and usage'),
              ),
              if (kDebugMode && catalog['sandbox_checkout_available'] == true)
                ListTile(
                  title: const Text('Subscription account'),
                  subtitle: Text(
                    _billingOrganization?.name ?? 'Personal account',
                  ),
                  trailing: _billingOrganization == null
                      ? null
                      : IconButton(
                          onPressed: _startingTrial
                              ? null
                              : () =>
                                    setState(() => _billingOrganization = null),
                          icon: const Icon(Icons.clear),
                        ),
                  onTap: _startingTrial
                      ? null
                      : () async {
                          final organization = await Navigator.of(context)
                              .push<ListingOrganization>(
                                MaterialPageRoute(
                                  builder: (_) => const OrganizationsScreen(
                                    selectOwner: true,
                                    representativeOnly: true,
                                  ),
                                ),
                              );
                          if (mounted && organization != null) {
                            setState(() => _billingOrganization = organization);
                          }
                        },
                ),
              if (_countryCode != null &&
                  (catalog['configured_features']
                          as Map?)?['subscription_enforcement'] ==
                      true)
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          ListingSelectionScreen(country: _countryCode!),
                    ),
                  ),
                  child: const Text('Choose active listings'),
                ),
              if (_countries.length > 1)
                DropdownButton<String>(
                  value: _countryCode,
                  items: _countries
                      .map(
                        (market) => DropdownMenuItem<String>(
                          value: market['code'] as String,
                          child: Text(market['name'] as String),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setState(() {
                    _countryCode = value;
                    _catalog = _load();
                  }),
                ),
              if (offers.isEmpty) const Text('No offers available.'),
              if (_countryCode != null && _billingOrganization == null)
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          OwnerStatisticsScreen(country: _countryCode!),
                    ),
                  ),
                  child: const Text('View listing statistics'),
                ),
              if (catalog['checkout_available'] != true)
                const Text(
                  'Paid checkout is currently unavailable. Searching, contacting owners, and basic verification remain free.',
                ),
              for (final offer in offers) ...[
                _offerCard(offer as Map, country, catalog),
                if (kDebugMode &&
                    catalog['sandbox_checkout_available'] == true &&
                    (catalog['configured_features']
                            as Map?)?['subscription_purchases'] ==
                        true &&
                    offer['kind'] == 'owner_plan' &&
                    ((offer['effective_price_minor'] ?? offer['price_minor'])
                            as int) >
                        0) ...[
                  TextButton(
                    onPressed: _startingTrial
                        ? null
                        : () => _checkout(offer['code'] as String, 'monthly'),
                    child: const Text(
                      'Development monthly checkout · no real charge',
                    ),
                  ),
                  if (offer['annual_price_minor'] != null)
                    TextButton(
                      onPressed: _startingTrial
                          ? null
                          : () => _checkout(offer['code'] as String, 'annual'),
                      child: Text(
                        'Development annual checkout · ${_price((offer['effective_annual_price_minor'] ?? offer['annual_price_minor']) as int, country['currency_decimals'] as int, country['currency_symbol'] as String)} · no real charge',
                      ),
                    ),
                ],
                if (_billingOrganization == null &&
                    offer['kind'] == 'owner_plan' &&
                    ((offer['terms']['trial_days'] as int?) ?? 0) > 0 &&
                    (catalog['configured_features']
                            as Map?)?['subscription_purchases'] ==
                        true)
                  TextButton(
                    onPressed: _startingTrial
                        ? null
                        : () => _trial(offer['code'] as String),
                    child: Text(
                      'Start ${offer['terms']['trial_days']}-day free trial · no automatic charge',
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}
