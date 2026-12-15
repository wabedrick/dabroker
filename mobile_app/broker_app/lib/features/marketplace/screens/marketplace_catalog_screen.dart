import 'package:broker_app/features/marketplace/models/listing_organization.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/marketplace_catalog.dart';
import '../providers/catalog_providers.dart';
import 'subscriptions_screen.dart';
import 'billing_history_screen.dart';
import 'listing_selection_screen.dart';
import 'organizations_screen.dart';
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
  final _route = Object();
  CatalogKey get _key => (
    route: _route,
    country: widget.initialCountry,
    organization: widget.initialOrganization,
  );
  String? get _countryCode => ref.read(catalogProvider(_key)).country;
  ListingOrganization? get _billingOrganization =>
      ref.read(catalogProvider(_key)).organization;
  bool get _startingTrial => ref.read(catalogProvider(_key)).busy;

  Future<void> _checkout(String plan, SubscriptionInterval interval) async {
    final controller = ref.read(catalogProvider(_key).notifier);
    if (!await controller.checkout(plan, interval)) return;
    try {
      if (!mounted || !controller.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const BillingHistoryScreen()),
      );
    } finally {
      controller.finishCommand();
    }
  }

  Future<void> _trial(String plan) async {
    final controller = ref.read(catalogProvider(_key).notifier);
    final country = _countryCode;
    if (!await controller.startTrial(plan)) return;
    try {
      if (!mounted || !controller.mounted || country == null) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SubscriptionsScreen(country: country),
        ),
      );
    } finally {
      controller.finishCommand();
    }
  }

  Widget _offerCard(
    CatalogOffer offer,
    CatalogCurrency currency,
    MarketplaceCatalog catalog,
  ) {
    final ownerPlan = offer.ownerPlan;
    final price = offer.price;
    final features = offer.features;
    final promotionsEnabled = catalog.promotionsEnabled;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(offer.name, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              price == BigInt.zero
                  ? 'Free'
                  : '${currency.format(price)}${ownerPlan ? ' / month' : ''}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            if (ownerPlan) ...[
              if (offer.code != 'free-owner')
                const Text('Priority placement in matching search results'),
              Text('${offer.activeListings} active listings'),
              if (offer.monthlyBoosts > 0)
                Text(
                  '${offer.monthlyBoosts} monthly boosts${promotionsEnabled ? '' : ' · available when promotions launch'}',
                ),
              if (offer.staffAccounts > 0)
                Text(
                  "Up to ${offer.staffAccounts} organization staff accounts",
                ),
              if (features.contains('basic_statistics'))
                const Text('Listing overview'),
              if (features.contains('advanced_statistics'))
                const Text('Enquiry and save statistics'),
            ] else
              Text(
                offer.kind == 'property_promotion'
                    ? '${offer.durationDays} days'
                    : 'Professional plan',
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = catalogProvider(_key);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    ref.listen(provider.select((value) => value.commandError), (_, message) {
      if (message != null) {
        ScaffoldMessenger.of(
          context,
        ).showAppSnackBar(AppSnackBar.error(content: Text(message)));
      }
    });
    return Scaffold(
      appBar: AppBar(title: const Text('Owner plans and promotions')),
      body: state.result.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: AppNotice.error(
            message: 'Could not load offers.',
            actionLabel: 'Retry',
            onAction: () => controller.load(),
          ),
        ),
        data: (catalog) {
          final offers = catalog.offers;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextButton(
                onPressed: _startingTrial || _countryCode == null
                    ? null
                    : () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => SubscriptionsScreen(
                            country: _countryCode ?? 'UG',
                            organization: _billingOrganization,
                          ),
                        ),
                      ),
                child: const Text('My plan and usage'),
              ),
              if (controller.allowSandboxCheckout &&
                  catalog.sandboxCheckoutAvailable)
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
                              : () => controller.chooseAccount(null),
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
                          if (mounted &&
                              controller.mounted &&
                              organization != null) {
                            controller.chooseAccount(organization);
                          }
                        },
                ),
              if (_countryCode != null && catalog.enforcementEnabled)
                TextButton(
                  onPressed: _startingTrial
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => ListingSelectionScreen(
                              country: _countryCode!,
                              organization: _billingOrganization?.id,
                            ),
                          ),
                        ),
                  child: const Text('Choose active listings'),
                ),
              if (state.markets.length > 1)
                DropdownButton<String>(
                  value: _countryCode,
                  items: state.markets
                      .map(
                        (market) => DropdownMenuItem<String>(
                          value: market.code,
                          child: Text(market.name),
                        ),
                      )
                      .toList(),
                  onChanged: _startingTrial
                      ? null
                      : (value) {
                          if (value != null) controller.load(country: value);
                        },
                ),
              if (offers.isEmpty) const Text('No offers available.'),
              if (_countryCode != null && _billingOrganization == null)
                TextButton(
                  onPressed: _startingTrial
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                OwnerStatisticsScreen(country: _countryCode!),
                          ),
                        ),
                  child: const Text('View listing statistics'),
                ),
              if (!catalog.checkoutAvailable)
                const Text(
                  'Paid checkout is currently unavailable. Searching, contacting owners, and basic verification remain free.',
                ),
              for (final offer in offers) ...[
                _offerCard(offer, catalog.currency!, catalog),
                if (controller.canCheckout(
                  offer,
                  SubscriptionInterval.monthly,
                )) ...[
                  TextButton(
                    onPressed: _startingTrial
                        ? null
                        : () => _checkout(
                            offer.code!,
                            SubscriptionInterval.monthly,
                          ),
                    child: const Text(
                      'Development monthly checkout · no real charge',
                    ),
                  ),
                  if (controller.canCheckout(
                    offer,
                    SubscriptionInterval.annual,
                  ))
                    TextButton(
                      onPressed: _startingTrial
                          ? null
                          : () => _checkout(
                              offer.code!,
                              SubscriptionInterval.annual,
                            ),
                      child: Text(
                        'Development annual checkout · ${catalog.currency!.format(offer.annualPrice!)} · no real charge',
                      ),
                    ),
                ],
                if (controller.canTrial(offer))
                  TextButton(
                    onPressed: _startingTrial
                        ? null
                        : () => _trial(offer.code!),
                    child: Text(
                      'Start ${offer.trialDays}-day free trial · no automatic charge',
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
