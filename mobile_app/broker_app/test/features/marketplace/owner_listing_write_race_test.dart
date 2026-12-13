import 'dart:async';
import 'package:broker_app/features/marketplace/providers/owner_listing_feed.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'late pagination cannot undo an acknowledged availability change',
    () async {
      final reads =
          <Completer<OwnerListingPage<({String id, bool available})>>>[];
      final update = Completer<({String id, bool available})>();
      final feed = OwnerListingFeed<({String id, bool available})>(
        fetch: (_) {
          final result =
              Completer<OwnerListingPage<({String id, bool available})>>();
          reads.add(result);
          return result.future;
        },
        idOf: (item) => item.id,
        deleteListing: (_) async {},
        updateAvailability: (_, _) => update.future,
      );
      addTearDown(feed.dispose);
      reads.first.complete(
        const OwnerListingPage([(id: 'a', available: true)], 1, 2),
      );
      await Future<void>.delayed(Duration.zero);
      final more = feed.loadMore();
      final write = feed.changeAvailability('a', false);
      update.complete((id: 'a', available: false));
      reads[1].complete(
        const OwnerListingPage([(id: 'a', available: true)], 2, 2),
      );
      await Future<void>.delayed(Duration.zero);
      expect(reads.length, 3);
      reads.last.completeError(Exception('offline during refresh'));
      await Future.wait([more, write]);
      expect(feed.state.items.single.available, false);
      expect(feed.state.hasMore, false);
      expect(feed.state.busyIds, isEmpty);
    },
  );
}
