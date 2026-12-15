import 'marketplace_money.dart';

class IncludedBoost {
  const IncludedBoost({
    this.canReserve = false,
    this.remaining = 0,
    this.allowance = 0,
    this.durationDays = 0,
    this.resetsAt,
    this.subscriptionEndsAt,
    this.planName,
    this.unavailableReason,
  });
  final bool canReserve;
  final int remaining;
  final int allowance;
  final int durationDays;
  final DateTime? resetsAt;
  final DateTime? subscriptionEndsAt;
  final String? planName;
  final String? unavailableReason;

  DateTime scheduleEnd(DateTime now) {
    final local = now.toLocal();
    var last =
        resetsAt?.toLocal().subtract(const Duration(minutes: 1)) ??
        DateTime(local.year, local.month + 1, 0, 23, 59);
    final ends = subscriptionEndsAt?.toLocal().subtract(
      Duration(days: durationDays),
    );
    if (ends != null && ends.isBefore(last)) last = ends;
    return last;
  }

  bool allowsStart(DateTime start, DateTime now) =>
      canReserve && !start.isBefore(now) && !start.isAfter(scheduleEnd(now));
}

DateTime packageScheduleEnd(DateTime now) {
  final local = now.toLocal();
  return DateTime(
    local.year,
    local.month,
    local.day + 90,
  ).subtract(const Duration(microseconds: 1));
}

class PromotionPackage {
  const PromotionPackage({
    required this.code,
    required this.name,
    required this.price,
    required this.durationDays,
    required this.placement,
  });
  final String code;
  final String name;
  final MarketplaceMoney price;
  final int durationDays;
  final String placement;
}

class PromotionCatalog {
  PromotionCatalog({
    this.title,
    this.boost = const IncludedBoost(),
    Iterable<PromotionPackage> packages = const [],
    this.sandboxCheckoutAvailable = false,
  }) : packages = List.unmodifiable(packages);
  final String? title;
  final IncludedBoost boost;
  final List<PromotionPackage> packages;
  final bool sandboxCheckoutAvailable;
}

class PromotionCampaign {
  const PromotionCampaign({
    required this.id,
    required this.state,
    this.startsAt,
    this.endsAt,
    this.impressions = 0,
    this.views = 0,
    this.enquiries = 0,
  });
  final String id;
  final String state;
  final DateTime? startsAt;
  final DateTime? endsAt;
  final int impressions;
  final int views;
  final int enquiries;
}

class PromotionPage {
  PromotionPage({
    required Iterable<PromotionCampaign> items,
    required this.page,
    required this.lastPage,
  }) : items = List.unmodifiable(items);
  final List<PromotionCampaign> items;
  final int page;
  final int lastPage;
}

class PromotionFailure implements Exception {
  const PromotionFailure(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}
