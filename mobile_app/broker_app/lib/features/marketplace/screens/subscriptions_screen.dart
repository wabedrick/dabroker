import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/properties/providers/property_list_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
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
  late Future<Map<String, dynamic>> _result;
  ListingOrganization? _organization;
  bool _busy = false;
  int _page = 1;
  String? _lastSubscriptionId;

  @override
  void initState() {
    super.initState();
    _organization = widget.organization;
    _result = _load();
  }

  Future<Map<String, dynamic>> _load() async {
    final dio = ref.read(dioClientProvider).dio;
    final scope = {
      'country': widget.country,
      if (_organization != null) 'organization': _organization!.id,
    };
    final responses = await Future.wait([
      dio.get('/marketplace/subscriptions/overview', queryParameters: scope),
      dio.get(
        '/marketplace/subscriptions',
        queryParameters: {...scope, 'page': _page},
      ),
    ]);
    final current =
        (responses[0].data['data']['current_plan'] as Map?)?['public_id']
            ?.toString();
    if (mounted && current != _lastSubscriptionId) {
      _lastSubscriptionId = current;
      refreshCachedPropertyResults(ref);
    }
    return {
      'overview': Map<String, dynamic>.from(responses[0].data['data'] as Map),
      'history': Map<String, dynamic>.from(responses[1].data as Map),
    };
  }

  void _reload({int? page}) => setState(() {
    _page = page ?? _page;
    _result = _load();
  });

  String _date(dynamic value) => value == null
      ? '—'
      : DateFormat.yMMMd().format(DateTime.parse(value as String).toLocal());

  Future<void> _chooseAccount() async {
    final selected = await Navigator.of(context).push<ListingOrganization>(
      MaterialPageRoute(
        builder: (_) => const OrganizationsScreen(
          selectOwner: true,
          representativeOnly: true,
        ),
      ),
    );
    if (!mounted || selected == null) return;
    setState(() {
      _organization = selected;
      _page = 1;
      _result = _load();
    });
  }

  Future<void> _cancel(String id) async {
    if (_busy) return;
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
    if (confirmed != true || !mounted || _busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(dioClientProvider)
          .dio
          .post('/marketplace/subscriptions/$id/cancel');
      if (mounted) _reload();
    } on DioException catch (error) {
      if (!mounted) return;
      final data = error.response?.data;
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.error(
          content: Text(
            data is Map && data['message'] is String
                ? data['message'] as String
                : 'Could not cancel. Retry.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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

  List<Widget> _overview(Map<String, dynamic> data) {
    final plan = data['current_plan'] as Map;
    final listings = data['listings'] as Map;
    final boosts = data['boosts'] as Map;
    final features = data['available_features'] as List? ?? [];
    final next = data['next_plan'] as Map?;
    final status = plan['status'] as String;
    final statusLabel = switch (status) {
      'trialing' => 'Free trial',
      'grace' => 'Grace period',
      'active' => 'Active',
      'free' => 'Free plan',
      _ => 'No plan configured',
    };
    return [
      Text(
        '${data['country']['name']} · ${_organization?.name ?? 'Personal account'}',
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
                    : () => setState(() {
                        _organization = null;
                        _page = 1;
                        _result = _load();
                      }),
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
                plan['name'] as String,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(statusLabel),
              if (plan['ends_at'] != null)
                Text('Period ends ${_date(plan['ends_at'])}'),
              if (plan['access_until'] != null)
                Text('Access through ${_date(plan['access_until'])}'),
              if (plan['cancelled_at'] != null)
                const Text('Cancelled · existing access is preserved'),
              if (status == 'grace')
                const Text(
                  'Your paid period has ended. New included boosts are unavailable during grace.',
                ),
              if (next != null)
                Text('${next['name']} starts ${_date(next['starts_at'])}'),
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
        listings['used'] as int,
        listings['limit'] as int?,
        listings['enforced'] == true
            ? '${listings['remaining'] ?? '—'} listing spaces remaining'
            : 'Plan allowance shown. Listing limits are not currently enforced.',
      ),
      if (listings['over_limit'] == true)
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text(
            'You are above this plan’s allowance. Your existing listings are preserved.',
          ),
        ),
      _metric(
        'Monthly boosts',
        boosts['used'] as int,
        boosts['allowance'] as int,
        '${boosts['remaining']} remaining · resets ${_date(boosts['resets_at'])}',
      ),
      if ((data['current_plan'] as Map?)?['priority_search'] == true)
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text(
            'Your eligible properties receive priority in matching default search results. Active search promotions appear first.',
          ),
        ),
      if (boosts['enabled'] != true)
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
      if (listings['enforced'] == true && listings['limit'] != null)
        TextButton(
          onPressed: _busy ? null : _chooseListings,
          child: const Text('Choose active listings'),
        ),
      if (data['checkout_available'] != true)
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
  Widget build(BuildContext context) => Scaffold(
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
    body: FutureBuilder<Map<String, dynamic>>(
      future: _result,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: AppNotice.error(
              message: "Could not load subscriptions.",
              actionLabel: 'Retry',
              onAction: () => _reload(),
            ),
          );
        }
        final result = snapshot.data!;
        final history = result['history'] as Map;
        final items = history['data'] as List;
        return RefreshIndicator(
          onRefresh: () async {
            _reload();
            try {
              await _result;
            } catch (_) {
              /* The retry state is rendered by FutureBuilder. */
            }
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              ..._overview(result['overview'] as Map<String, dynamic>),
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
                    title: Text(item['plan_name'] as String),
                    subtitle: Text(
                      '${item['country_code']} · ${item['status']}\nPeriod ends ${_date(item['ends_at'] ?? item['grace_ends_at'])}${item['cancelled_at'] != null ? '\nCancelled' : ''}',
                    ),
                    trailing:
                        item['cancelled_at'] == null &&
                            item['can_cancel'] != false &&
                            [
                              'pending',
                              'trialing',
                              'active',
                            ].contains(item['status'])
                        ? TextButton(
                            onPressed: _busy
                                ? null
                                : () => _cancel(item['public_id'] as String),
                            child: const Text('Cancel'),
                          )
                        : null,
                  ),
                ),
              if ((history['last_page'] as int? ?? 1) > 1)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: _busy || _page <= 1
                          ? null
                          : () => _reload(page: _page - 1),
                      child: const Text('Previous'),
                    ),
                    Text('Page $_page of ${history['last_page']}'),
                    TextButton(
                      onPressed: _busy || _page >= (history['last_page'] as int)
                          ? null
                          : () => _reload(page: _page + 1),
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
