import 'dart:async';
import 'package:broker_app/features/marketplace/providers/owner_listing_feed.dart';
import 'package:flutter_test/flutter_test.dart';

typedef Item = ({String id, bool available});
Item item(String id, [bool available = true]) => (id: id, available: available);

void main() {
  late List<({int page, Completer<OwnerListingPage<Item>> result})> requests;
  late OwnerListingFeed<Item> feed;
  late List<Completer<void>> deletions;
  late List<Completer<Item>> updates;
  setUp(() {
    requests = [];
    deletions = [];
    updates = [];
    feed = OwnerListingFeed<Item>(
      fetch: (page) {
        final result = Completer<OwnerListingPage<Item>>();
        requests.add((page: page, result: result));
        return result.future;
      },
      idOf: (item) => item.id,
      deleteListing: (_) {
        final result = Completer<void>();
        deletions.add(result);
        return result.future;
      },
      updateAvailability: (_, _) {
        final result = Completer<Item>();
        updates.add(result);
        return result.future;
      },
    );
  });
  tearDown(() {
    if (feed.mounted) feed.dispose();
  });
  Future<void> complete(
    int request,
    List<Item> items,
    int page, [
    int last = 3,
  ]) async {
    requests[request].result.complete(OwnerListingPage(items, page, last));
    await Future<void>.delayed(Duration.zero);
  }

  test(
    'loads actual API pages, merges duplicates and prevents duplicate loads',
    () async {
      await complete(0, [item('a')], 1);
      final more = feed.loadMore();
      await feed.loadMore();
      expect(requests.map((r) => r.page), [1, 2]);
      await complete(1, [item('a', false), item('b')], 2, 2);
      await more;
      expect(feed.state.items, [item('a', false), item('b')]);
      expect(feed.state.hasMore, false);
      await feed.loadMore();
      expect(requests.length, 2);
    },
  );
  test('failed next page retains rows and retries the same page', () async {
    await complete(0, [item('a')], 1);
    final more = feed.loadMore();
    requests[1].result.completeError(Exception('offline'));
    await more;
    expect(feed.state.items, [item('a')]);
    expect(feed.state.page, 1);
    final retry = feed.loadMore();
    expect(requests.last.page, 2);
    await complete(2, [item('b')], 2);
    await retry;
    expect(feed.state.error, null);
  });
  test(
    'refresh keeps rows, supersedes old page and blocks pagination on failure',
    () async {
      await complete(0, [item('a')], 1);
      final more = feed.loadMore();
      final refresh = feed.refresh();
      expect(feed.state.items, [item('a')]);
      expect(feed.state.refreshing, true);
      await complete(1, [item('old')], 2);
      await more;
      expect(feed.state.items, [item('a')]);
      requests[2].result.completeError(Exception('offline'));
      await refresh;
      expect(feed.state.items, [item('a')]);
      expect(feed.state.hasMore, false);
      await feed.loadMore();
      expect(requests.length, 3);
      final retry = feed.refresh();
      await complete(3, [item('new')], 1);
      await retry;
      expect(feed.state.items, [item('new')]);
    },
  );
  test('latest refresh wins and disposed results are ignored', () async {
    final refresh = feed.refresh();
    await complete(1, [item('new')], 1);
    await refresh;
    await complete(0, [item('old')], 1);
    expect(feed.state.items.single.id, 'new');
    final more = feed.loadMore();
    feed.dispose();
    await complete(2, [item('late')], 2);
    await more;
  });
  test('unexpected page is rejected without skipping rows', () async {
    await complete(0, [item('a')], 1);
    final more = feed.loadMore();
    await complete(1, [item('bad')], 3);
    await more;
    expect(feed.state.page, 1);
    expect(feed.state.items, [item('a')]);
    expect(feed.state.error, isNotNull);
  });
  test(
    'deletion is single flight and restarts pagination after offsets shift',
    () async {
      await complete(0, [item('a'), item('b')], 1);
      final deletion = feed.delete('a');
      await feed.delete('a');
      expect(deletions.length, 1);
      expect(feed.state.busyIds, {'a'});
      deletions.single.complete();
      await Future<void>.delayed(Duration.zero);
      expect(feed.state.items, [item('b')]);
      expect(requests.last.page, 1);
      requests.last.result.completeError(Exception('offline'));
      await deletion;
      expect(feed.state.items, [item('b')]);
      expect(feed.state.hasMore, false);
      expect(feed.state.busyIds, isEmpty);
    },
  );
  test('mutation failures retain listing and clear busy state', () async {
    await complete(0, [item('a')], 1);
    final result = feed.changeAvailability('a', false);
    final assertion = expectLater(result, throwsException);
    updates.single.completeError(Exception('not permitted'));
    await assertion;
    expect(feed.state.items.single.available, true);
    expect(feed.state.busyIds, isEmpty);
  });
  test('availability keeps server response if refreshing fails', () async {
    await complete(0, [item('a')], 1);
    final result = feed.changeAvailability('a', false);
    updates.single.complete(item('a', false));
    await Future<void>.delayed(Duration.zero);
    requests.last.result.completeError(Exception('offline'));
    await result;
    expect(feed.state.items.single.available, false);
    expect(feed.state.busyIds, isEmpty);
  });
}
