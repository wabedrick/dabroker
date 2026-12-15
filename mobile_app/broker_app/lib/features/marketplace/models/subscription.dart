typedef SubscriptionScope = ({String country, String? organization});

class SubscriptionPlan {
  const SubscriptionPlan({
    required this.name,
    required this.status,
    this.id,
    this.endsAt,
    this.accessUntil,
    this.cancelledAt,
    this.prioritySearch = false,
  });
  final String? id;
  final String name;
  final String status;
  final DateTime? endsAt;
  final DateTime? accessUntil;
  final DateTime? cancelledAt;
  final bool prioritySearch;

  String get statusLabel => switch (status) {
    'trialing' => 'Free trial',
    'grace' => 'Grace period',
    'active' => 'Active',
    'free' => 'Free plan',
    _ => 'No plan configured',
  };
}

class UpcomingSubscriptionPlan {
  const UpcomingSubscriptionPlan({required this.name, required this.startsAt});
  final String name;
  final DateTime? startsAt;
}

class SubscriptionListingAllowance {
  const SubscriptionListingAllowance({
    required this.used,
    required this.limit,
    required this.remaining,
    required this.enforced,
    required this.overLimit,
  });
  final int used;
  final int? limit;
  final int? remaining;
  final bool enforced;
  final bool overLimit;
  bool get canChooseListings => enforced && limit != null;
}

class SubscriptionBoostAllowance {
  const SubscriptionBoostAllowance({
    required this.used,
    required this.allowance,
    required this.remaining,
    required this.enabled,
    required this.resetsAt,
  });
  final int used;
  final int allowance;
  final int remaining;
  final bool enabled;
  final DateTime? resetsAt;
}

class SubscriptionOverview {
  SubscriptionOverview({
    required this.countryName,
    required this.plan,
    required this.nextPlan,
    required this.listings,
    required this.boosts,
    required Iterable<String> features,
    required this.checkoutAvailable,
  }) : features = List.unmodifiable(features);
  final String countryName;
  final SubscriptionPlan? plan;
  final UpcomingSubscriptionPlan? nextPlan;
  final SubscriptionListingAllowance listings;
  final SubscriptionBoostAllowance boosts;
  final List<String> features;
  final bool checkoutAvailable;
}

class SubscriptionHistoryEntry {
  const SubscriptionHistoryEntry({
    required this.id,
    required this.planName,
    required this.country,
    required this.status,
    this.endsAt,
    this.graceEndsAt,
    this.cancelledAt,
    required this.canCancel,
  });
  final String id;
  final String planName;
  final String country;
  final String status;
  final DateTime? endsAt;
  final DateTime? graceEndsAt;
  final DateTime? cancelledAt;
  final bool canCancel;
  bool get supportsCancellation =>
      cancelledAt == null &&
      canCancel &&
      const ['pending', 'trialing', 'active'].contains(status);
}

class SubscriptionHistoryPage {
  SubscriptionHistoryPage({
    required Iterable<SubscriptionHistoryEntry> entries,
    required this.lastPage,
  }) : entries = List.unmodifiable(entries);
  final List<SubscriptionHistoryEntry> entries;
  final int lastPage;
}

class SubscriptionSnapshot {
  const SubscriptionSnapshot({required this.overview, required this.history});
  final SubscriptionOverview overview;
  final SubscriptionHistoryPage history;
}

class SubscriptionListing {
  const SubscriptionListing({
    required this.id,
    required this.title,
    required this.available,
  });
  final String id;
  final String title;
  final bool available;
}

class SubscriptionListingOptions {
  SubscriptionListingOptions({
    required this.limit,
    required Iterable<SubscriptionListing> listings,
  }) : listings = List.unmodifiable(listings);
  final int? limit;
  final List<SubscriptionListing> listings;
}

class SubscriptionFailure implements Exception {
  const SubscriptionFailure(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}
