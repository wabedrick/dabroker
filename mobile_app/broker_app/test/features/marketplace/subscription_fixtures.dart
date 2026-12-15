import 'package:broker_app/features/marketplace/models/subscription.dart';

Map<String, dynamic> subscriptionOverviewJson() => {
  'country': {'name': 'Uganda'},
  'current_plan': {
    'public_id': 'subscription',
    'name': 'Owner Plus',
    'status': 'active',
    'ends_at': '2026-12-20T10:00:00Z',
    'access_until': '2026-12-23T10:00:00Z',
    'cancelled_at': null,
    'priority_search': true,
  },
  'next_plan': {'name': 'Owner Pro', 'starts_at': '2026-12-23T10:00:00Z'},
  'listings': {
    'used': 2,
    'limit': 3,
    'remaining': 1,
    'enforced': true,
    'over_limit': false,
  },
  'boosts': {
    'used': 1,
    'allowance': 2,
    'remaining': 1,
    'enabled': true,
    'resets_at': '2027-01-01T00:00:00Z',
  },
  'available_features': ['advanced_statistics'],
  'checkout_available': false,
};

SubscriptionOverview subscriptionOverview({
  String? id = 'subscription',
  bool noPlan = false,
}) => SubscriptionOverview(
  countryName: 'Uganda',
  plan: noPlan
      ? null
      : SubscriptionPlan(
          id: id,
          name: 'Owner Plus',
          status: 'active',
          endsAt: DateTime.utc(2026, 12, 20),
          accessUntil: DateTime.utc(2026, 12, 23),
          prioritySearch: true,
        ),
  nextPlan: null,
  listings: const SubscriptionListingAllowance(
    used: 2,
    limit: 3,
    remaining: 1,
    enforced: true,
    overLimit: false,
  ),
  boosts: const SubscriptionBoostAllowance(
    used: 1,
    allowance: 2,
    remaining: 1,
    enabled: true,
    resetsAt: null,
  ),
  features: ['advanced_statistics'],
  checkoutAvailable: false,
);

SubscriptionHistoryEntry subscriptionEntry({
  String id = 'subscription',
  bool canCancel = true,
  String status = 'active',
  DateTime? cancelledAt,
}) => SubscriptionHistoryEntry(
  id: id,
  planName: 'Owner Plus',
  country: 'UG',
  status: status,
  endsAt: DateTime.utc(2026, 12, 20),
  graceEndsAt: DateTime.utc(2026, 12, 23),
  canCancel: canCancel,
  cancelledAt: cancelledAt,
);

SubscriptionListingOptions subscriptionOptions({
  int? limit = 1,
  bool empty = false,
}) => SubscriptionListingOptions(
  limit: limit,
  listings: empty
      ? []
      : const [
          SubscriptionListing(id: 'a', title: 'House', available: true),
          SubscriptionListing(id: 'b', title: 'Land', available: false),
        ],
);
