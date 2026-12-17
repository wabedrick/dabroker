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
