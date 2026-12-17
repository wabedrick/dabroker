import '../models/account_activity.dart';

abstract interface class ActivityRepository {
  Future<AccountActivityPage> fetch({int page = 1});
  Future<void> markRead(String id);
  Future<void> markAllRead();
}
