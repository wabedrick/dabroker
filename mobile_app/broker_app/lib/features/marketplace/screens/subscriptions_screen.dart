import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../models/listing_organization.dart';
import '../models/subscription.dart';
import '../providers/subscription_providers.dart';
import 'billing_history_screen.dart';
import 'listing_selection_screen.dart';
import 'marketplace_catalog_screen.dart';
import 'organizations_screen.dart';
import 'owner_statistics_screen.dart';

class SubscriptionsScreen extends ConsumerStatefulWidget {
  const SubscriptionsScreen({
    super.key,
    this.country = 'UG',
    this.organization,
  });
  final String country;
  final ListingOrganization? organization;

  @override
  ConsumerState<SubscriptionsScreen> createState() =>
      _SubscriptionsScreenState();
}

class _SubscriptionsScreenState extends ConsumerState<SubscriptionsScreen> {
  final _route = Object();
  SubscriptionsKey get _key => (
    route: _route,
    country: widget.country,
    organization: widget.organization,
  );
  ListingOrganization? get _organization =>
      ref.read(subscriptionsProvider(_key)).organization;
  bool get _busy => ref.read(subscriptionsProvider(_key)).busy;

  Future<void> _reload({int? page}) =>
      ref.read(subscriptionsProvider(_key).notifier).load(page: page);

  String _date(DateTime? value) =>
      value == null ? '—' : DateFormat.yMMMd().format(value.toLocal());

  Future<void> _chooseAccount() async {
    final controller = ref.read(subscriptionsProvider(_key).notifier);
    final selected = await Navigator.of(context).push<ListingOrganization>(
      MaterialPageRoute(
        builder: (_) => const OrganizationsScreen(
          selectOwner: true,
          representativeOnly: true,
        ),
      ),
    );
    if (!mounted || !controller.mounted || selected == null) return;
    await controller.chooseAccount(selected);
  }

  Future<void> _cancel(String id) async {
    final controller = ref.read(subscriptionsProvider(_key).notifier);
    if (!controller.canCancel(id)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel subscription?'),
        content: const Text(
          'Access already granted stays available until its end date. A pending subscription will be closed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep subscription'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm cancellation'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || !controller.mounted) return;
    await controller.cancel(id);
  }

  Future<void> _viewPlans() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MarketplaceCatalogScreen(
          initialCountry: widget.country,
          initialOrganization: _organization,
        ),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _chooseListings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ListingSelectionScreen(
          country: widget.country,
          organization: _organization?.id,
        ),
      ),
    );
    if (mounted) _reload();
  }

  Widget _metric(String label, int used, int? allowance, String detail) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(
            allowance == null ? '$used used' : '$used / $allowance',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          if (allowance != null && allowance > 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(
                value: (used / allowance).clamp(0.0, 1.0),
              ),
            ),
          Text(detail),
        ],
      ),
    ),
  );

  List<Widget> _overview(SubscriptionOverview data) {
    final plan = data.plan;
    final listings = data.listings;
    final boosts = data.boosts;
    final features = data.features;
    final next = data.nextPlan;
    final status = plan?.status;
    final statusLabel = plan?.statusLabel ?? 'No plan configured';
    return [
      Text(
        '${data.countryName} · ${_organization?.name ?? 'Personal account'}',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Subscription account'),
        subtitle: Text(_organization?.name ?? 'Personal account'),
        onTap: _busy ? null : _chooseAccount,
        trailing: _organization == null
            ? const Icon(Icons.business_outlined)
            : IconButton(
                tooltip: 'Switch to personal account',
                onPressed: _busy
                    ? null
                    : () => ref
                          .read(subscriptionsProvider(_key).notifier)
                          .chooseAccount(null),
                icon: const Icon(Icons.clear),
              ),
      ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                plan?.name ?? 'No plan configured',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(statusLabel),
              if (plan?.endsAt != null)
                Text('Period ends ${_date(plan?.endsAt)}'),
              if (plan?.accessUntil != null)
                Text('Access through ${_date(plan?.accessUntil)}'),
              if (plan?.cancelledAt != null)
                const Text('Cancelled · existing access is preserved'),
              if (status == 'grace')
                const Text(
                  'Your paid period has ended. New included boosts are unavailable during grace.',
                ),
              if (next != null)
                Text('${next.name} starts ${_date(next.startsAt)}'),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _busy ? null : _viewPlans,
                child: const Text('Compare owner plans'),
              ),
            ],
          ),
        ),
      ),
      _metric(
        'Active listings',
        listings.used,
        listings.limit,
        listings.enforced
            ? '${listings.remaining ?? '—'} listing spaces remaining'
            : 'Plan allowance shown. Listing limits are not currently enforced.',
      ),
      if (listings.overLimit)
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text(
            'You are above this plan’s allowance. Your existing listings are preserved.',
          ),
        ),
      _metric(
        'Monthly boosts',
        boosts.used,
        boosts.allowance,
        '${boosts.remaining} remaining · resets ${_date(boosts.resetsAt)}',
      ),
      if (plan?.prioritySearch == true)
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text(
            'Your eligible properties receive priority in matching default search results. Active search promotions appear first.',
          ),
        ),
      if (!boosts.enabled)
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text('Property promotions are not currently enabled.'),
        ),
      if (features.contains('advanced_statistics'))
        TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => OwnerStatisticsScreen(
                country: widget.country,
                organization: _organization?.id,
              ),
            ),
          ),
          child: const Text('View listing statistics'),
        ),
      if (listings.canChooseListings)
        TextButton(
          onPressed: _busy ? null : _chooseListings,
          child: const Text('Choose active listings'),
        ),
      if (!data.checkoutAvailable)
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text(
            'Paid subscriptions are not available yet. No payment will be taken.',
          ),
        ),
      TextButton(
        onPressed: () async {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const BillingHistoryScreen(),
            ),
          );
          if (mounted) _reload();
        },
        child: const Text('Billing history and receipts'),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final provider = subscriptionsProvider(_key);
    final state = ref.watch(provider);
    ref.listen(provider.select((value) => value.commandError), (_, message) {
      if (message != null) {
        ScaffoldMessenger.of(
          context,
        ).showAppSnackBar(AppSnackBar.error(content: Text(message)));
      }
    });
    return Scaffold(
      appBar: AppBar(
        title: const Text('My subscriptions'),
        actions: [
          IconButton(
            tooltip: 'Refresh subscriptions',
            onPressed: _busy ? null : () => _reload(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: state.result.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: AppNotice.error(
            message: 'Could not load subscriptions.',
            actionLabel: 'Retry',
            onAction: _reload,
          ),
        ),
        data: (result) {
          final history = result.history;
          final items = history.entries;
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                ..._overview(result.overview),
                const SizedBox(height: 16),
                Text(
                  'Subscription history',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const Text(
                  'Trials never renew automatically. Cancelling preserves access already granted until its end date.',
                ),
                if (items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No subscription history for this account.'),
                  ),
                for (final item in items)
                  Card(
                    child: ListTile(
                      title: Text(item.planName),
                      subtitle: Text(
                        '${item.country} · ${item.status}\nPeriod ends ${_date(item.endsAt ?? item.graceEndsAt)}${item.cancelledAt != null ? '\nCancelled' : ''}',
                      ),
                      trailing: item.supportsCancellation
                          ? TextButton(
                              onPressed: _busy ? null : () => _cancel(item.id),
                              child: const Text('Cancel'),
                            )
                          : null,
                    ),
                  ),
                if (history.lastPage > 1)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton(
                        onPressed: _busy || state.page <= 1
                            ? null
                            : () => _reload(page: state.page - 1),
                        child: const Text('Previous'),
                      ),
                      Text('Page ${state.page} of ${history.lastPage}'),
                      TextButton(
                        onPressed: _busy || state.page >= history.lastPage
                            ? null
                            : () => _reload(page: state.page + 1),
                        child: const Text('Next'),
                      ),
                    ],
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
