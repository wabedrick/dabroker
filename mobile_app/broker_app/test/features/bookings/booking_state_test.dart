import 'dart:async';
import 'package:broker_app/data/models/booking.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/features/bookings/providers/booking_decision_provider.dart';
import 'package:broker_app/features/bookings/providers/booking_list_provider.dart';
import 'package:broker_app/features/bookings/providers/booking_provider.dart';
import 'package:broker_app/features/bookings/repositories/booking_repository.dart';
import 'package:flutter_test/flutter_test.dart';

Booking booking({
  String id = 'booking',
  String status = 'pending',
  int guest = 2,
}) => Booking(
  id: 1,
  publicId: id,
  userId: guest,
  lodgingId: 1,
  checkIn: DateTime(2027, 1, 10),
  checkOut: DateTime(2027, 1, 12),
  guestsCount: 2,
  roomsCount: 1,
  totalPrice: 100,
  priceCurrency: 'UGX',
  status: status,
  lodging: const Lodging(id: 'lodge', hostId: 1, title: 'Demo stay'),
);

class Repository extends Fake implements BookingRepository {
  final reads = <Completer<Booking>>[];
  final pages = <({int page, bool host, Completer<BookingPage> result})>[];
  final updates = <({String status, Completer<Booking> result})>[];
  final creates = <Completer<Booking>>[];
  @override
  Future<Booking> getBooking(String id) {
    final c = Completer<Booking>();
    reads.add(c);
    return c.future;
  }

  @override
  Future<BookingPage> getPage({required bool host, required int page}) {
    final c = Completer<BookingPage>();
    pages.add((page: page, host: host, result: c));
    return c.future;
  }

  @override
  Future<Booking> updateBookingStatus(
    String id,
    String status, {
    String? reason,
  }) {
    final c = Completer<Booking>();
    updates.add((status: status, result: c));
    return c.future;
  }

  @override
  Future<Booking> createBooking(Map<String, dynamic> data) {
    final c = Completer<Booking>();
    creates.add(c);
    return c.future;
  }
}

Future<void> drain() => Future<void>.delayed(Duration.zero);

void main() {
  late Repository repository;
  setUp(() => repository = Repository());
  test(
    'an already applied decision refreshes the receipt without repeating a write',
    () async {
      final controller = BookingDecisionNotifier(repository, 'booking', 1);
      addTearDown(controller.dispose);
      final result = controller.decide(
        'confirmed',
        (_) async => throw StateError('No dialog needed'),
      );
      repository.reads.single.complete(booking(status: 'confirmed'));
      expect((await result)!.status, 'confirmed');
      expect(repository.updates, isEmpty);
    },
  );
  test('mismatched booking response cannot authorize a decision', () async {
    final controller = BookingDecisionNotifier(repository, 'booking', 1);
    addTearDown(controller.dispose);
    final result = controller.decide('confirmed', (_) async => true);
    repository.reads.single.complete(booking(id: 'other'));
    expect(await result, null);
    expect(repository.updates, isEmpty);
  });
  test(
    'host and guest lists use actual metadata and retry a failed page without losing rows',
    () async {
      final feed = BookingListNotifier(repository, true);
      addTearDown(feed.dispose);
      repository.pages.single.result.complete(BookingPage([booking()], 1, 2));
      await drain();
      final more = feed.loadMore();
      await feed.loadMore();
      expect(repository.pages.length, 2);
      expect(repository.pages.last.host, true);
      repository.pages.last.result.completeError(Exception('offline'));
      await more;
      expect(feed.state.items.single.publicId, 'booking');
      final retry = feed.loadMore();
      expect(repository.pages.last.page, 2);
      repository.pages.last.result.complete(
        BookingPage([booking(status: 'confirmed'), booking(id: 'next')], 2, 2),
      );
      await retry;
      expect(feed.state.items.length, 2);
      expect(feed.state.items.first.status, 'confirmed');
      expect(feed.state.hasMore, false);
    },
  );
  test(
    'refresh ignores a stale next page and retains cached reservations after failure',
    () async {
      final feed = BookingListNotifier(repository, false);
      addTearDown(feed.dispose);
      repository.pages.single.result.complete(BookingPage([booking()], 1, 2));
      await drain();
      final more = feed.loadMore();
      final refresh = feed.refresh();
      repository.pages[1].result.complete(
        BookingPage([booking(id: 'stale')], 2, 2),
      );
      await more;
      repository.pages[2].result.completeError(Exception('offline'));
      await refresh;
      expect(feed.state.items.single.publicId, 'booking');
      expect(feed.state.hasMore, false);
    },
  );
  test(
    'acknowledged decisions retire older reads and remain visible when refreshing fails',
    () async {
      final feed = BookingListNotifier(repository, true);
      addTearDown(feed.dispose);
      repository.pages.single.result.complete(BookingPage([booking()], 1, 2));
      await drain();
      final more = feed.loadMore();
      feed.replace(booking(status: 'confirmed'));
      repository.pages[1].result.complete(BookingPage([booking()], 2, 2));
      await more;
      repository.pages[2].result.completeError(Exception('offline'));
      await drain();
      expect(feed.state.items.single.status, 'confirmed');
      expect(feed.state.hasMore, false);
    },
  );
  test(
    'decision fetches current record before confirmation and submits only once',
    () async {
      final controller = BookingDecisionNotifier(repository, 'booking', 1);
      addTearDown(controller.dispose);
      final confirmation = Completer<bool>();
      final result = controller.decide('confirmed', (fresh) {
        expect(fresh.status, 'pending');
        return confirmation.future;
      });
      expect(await controller.decide('confirmed', (_) async => true), null);
      repository.reads.single.complete(booking());
      await drain();
      expect(repository.updates, isEmpty);
      confirmation.complete(true);
      await drain();
      expect(repository.updates.single.status, 'confirmed');
      repository.updates.single.result.complete(booking(status: 'confirmed'));
      expect((await result)!.status, 'confirmed');
      expect(controller.state.isLoading, false);
    },
  );
  test(
    'cancelled dialog and stale booking status never send a mutation',
    () async {
      final controller = BookingDecisionNotifier(repository, 'booking', 1);
      addTearDown(controller.dispose);
      final declined = controller.decide('confirmed', (_) async => false);
      repository.reads.last.complete(booking());
      expect(await declined, null);
      var shown = false;
      final stale = controller.decide('confirmed', (_) async {
        shown = true;
        return true;
      });
      repository.reads.last.complete(booking(status: 'cancelled'));
      expect(await stale, null);
      expect(shown, false);
      expect(repository.updates, isEmpty);
    },
  );
  test(
    'guest cannot confirm or complete and unrelated account cannot cancel',
    () async {
      for (final action in ['confirmed', 'completed', 'cancelled']) {
        final controller = BookingDecisionNotifier(
          repository,
          'booking',
          action == 'cancelled' ? 3 : 2,
        );
        final result = controller.decide(action, (_) async => true);
        repository.reads.last.complete(
          booking(status: action == 'completed' ? 'confirmed' : 'pending'),
        );
        expect(await result, null);
        expect(repository.updates, isEmpty);
        controller.dispose();
      }
    },
  );
  test(
    'guest can cancel own booking and host can complete a confirmed stay',
    () async {
      for (final actor in [1, 2]) {
        final controller = BookingDecisionNotifier(
          repository,
          'booking',
          actor,
        );
        final target = actor == 1 ? 'completed' : 'cancelled';
        final result = controller.decide(target, (_) async => true);
        repository.reads.last.complete(booking(status: 'confirmed'));
        await drain();
        repository.updates.last.result.complete(booking(status: target));
        expect((await result)!.status, target);
        controller.dispose();
      }
    },
  );
  test(
    'disposed decision cannot write after confirmation or expose a late result',
    () async {
      final controller = BookingDecisionNotifier(repository, 'booking', 1);
      final confirm = Completer<bool>();
      final result = controller.decide('confirmed', (_) => confirm.future);
      repository.reads.single.complete(booking());
      await drain();
      controller.dispose();
      confirm.complete(true);
      expect(await result, null);
      expect(repository.updates, isEmpty);
    },
  );
  test(
    'booking creation is single flight and ignores results after session disposal',
    () async {
      final notifier = BookingNotifier(repository);
      final first = notifier.createBooking({});
      expect(await notifier.createBooking({}), null);
      expect(repository.creates.length, 1);
      notifier.dispose();
      repository.creates.single.complete(booking());
      expect(await first, null);
    },
  );
}
