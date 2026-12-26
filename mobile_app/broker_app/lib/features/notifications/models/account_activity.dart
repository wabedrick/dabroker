/// What a notification opens when tapped.
typedef ActivityTarget = ({String kind, String id});

/// One entry in the account's notification inbox.
class AccountActivity {
  const AccountActivity({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    this.target,
    this.readAt,
  });

  final String id;

  /// Machine event name, e.g. `booking.confirmed` or `auction.outbid`.
  final String type;
  final String title;
  final String body;
  final DateTime createdAt;
  final ActivityTarget? target;
  final DateTime? readAt;

  bool get isRead => readAt != null;

  /// The event family before the dot, used for icons.
  String get family => type.split('.').first;

  String? get bookingId =>
      family == 'booking' &&
          target?.kind == 'booking' &&
          target!.id.trim().isNotEmpty
      ? target!.id
      : null;

  bool get isCancellation =>
      type.startsWith('booking.cancelled') ||
      type == 'booking.declined' ||
      (type == 'booking.status' && body.toLowerCase().endsWith('cancelled.'));

  AccountActivity markedRead(DateTime at) => AccountActivity(
    id: id,
    type: type,
    title: title,
    body: body,
    createdAt: createdAt,
    target: target,
    readAt: readAt ?? at,
  );
}

/// One card per booking. Other activity, including individual chat messages,
/// stays separate even when several events open the same screen.
class ActivityCardData {
  ActivityCardData(this.latest, this.unreadIds);

  final AccountActivity latest;
  final List<String> unreadIds;

  static List<ActivityCardData> group(Iterable<AccountActivity> items) {
    final groups = <(String, String), ActivityCardData>{};
    for (final item in items) {
      final booking = item.bookingId;
      final key = booking == null ? ('event', item.id) : ('booking', booking);
      final existing = groups[key];
      final unread = existing?.unreadIds ?? <String>[];
      if (!item.isRead) unread.add(item.id);
      // Requests and cancellations can be recorded in the same second.
      if (existing == null ||
          item.createdAt.isAfter(existing.latest.createdAt) ||
          (item.createdAt == existing.latest.createdAt &&
              item.isCancellation &&
              !existing.latest.isCancellation)) {
        groups[key] = ActivityCardData(item, unread);
      }
    }
    return groups.values.toList(growable: false);
  }
}

class AccountActivityPage {
  AccountActivityPage({
    required Iterable<AccountActivity> items,
    required this.page,
    required this.lastPage,
  }) : items = List.unmodifiable(items);
  final List<AccountActivity> items;
  final int page;
  final int lastPage;
}

class ActivityFailure implements Exception {
  const ActivityFailure(this.message);
  final String message;
  @override
  String toString() => message;
}
