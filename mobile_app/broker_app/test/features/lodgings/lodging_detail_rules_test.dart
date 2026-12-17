import 'dart:async';

import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/lodging_room.dart';
import 'package:broker_app/features/lodgings/models/lodging_booking_draft.dart';
import 'package:broker_app/features/lodgings/models/lodging_detail_facts.dart';
import 'package:broker_app/features/lodgings/models/lodging_inventory.dart';
import 'package:broker_app/features/lodgings/providers/lodging_detail_controller.dart';
import 'package:broker_app/features/lodgings/repositories/lodging_repository.dart';
import 'package:flutter/material.dart' show DateTimeRange;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Lodgings extends Mock implements LodgingRepository {}

void main() {
  const lodging = Lodging(
    id: 'l1',
    title: 'Lake Lodge',
    pricePerNight: 80,
    currency: 'USD',
    maxGuests: 2,
    totalRooms: 5,
  );
  const suite = LodgingRoom(
    id: 'r1',
    name: 'Suite',
    price: 150.5,
    capacity: 3,
    quantity: 2,
  );
  final checkIn = DateTime(2026, 12, 20);
  final checkOut = DateTime(2026, 12, 23);

  group('booking draft', () {
    test('rooms and guests stay within capacity and availability', () {
      var draft = LodgingBookingDraft.start(
        lodging,
        checkIn: checkIn,
        checkOut: checkOut,
        rooms: 0,
      );
      expect(draft.rooms, 1);
      expect(draft.nights, 3);
      // Unknown availability: the lodging's size caps the rooms.
      expect(draft.maxRooms, 5);
      expect(draft.canSubmit, isFalse);

      draft = draft.addRoom().addRoom().addRoom();
      for (var i = 0; i < 10; i++) {
        draft = draft.addGuest();
      }
      expect((draft.rooms, draft.guests), (4, 8));

      // Fewer free rooms than chosen: rooms and guests shrink to fit.
      draft = draft.withAvailability(2);
      expect((draft.rooms, draft.guests), (2, 4));
      expect(draft.takesAllRooms, isTrue);
      expect(draft.canAddRoom, isFalse);
      expect(draft.canSubmit, isTrue);

      expect(draft.removeRoom().guests, 2);
      expect(draft.withAvailability(0).soldOut, isTrue);
      expect(draft.withAvailability(0).canSubmit, isFalse);
      // A failed check blocks booking until it is retried.
      expect(draft.withAvailability(null).canSubmit, isFalse);
      // New dates forget the old availability.
      expect(draft.withDates(checkIn, checkOut).available, isNull);
    });

    test('a room type caps rooms by its quantity and prices by its rate', () {
      var draft = LodgingBookingDraft.start(
        lodging,
        room: suite,
        checkIn: checkIn,
        checkOut: checkOut,
      ).withAvailability(4);
      expect(draft.maxRooms, 2);
      expect(draft.maxGuests, 3);
      expect(draft.rate, 150.5);
      draft = draft.addRoom().addRoom();
      expect(draft.rooms, 2);
      expect(draft.toRequest(notes: 'Late arrival'), {
        'lodging_id': 'l1',
        'lodging_room_id': 'r1',
        'check_in': checkIn.toIso8601String(),
        'check_out': checkOut.toIso8601String(),
        'guests_count': 1,
        'rooms_count': 2,
        'notes': 'Late arrival',
      });
    });

    test('a stay over the booking limit cannot be sent', () {
      final draft = LodgingBookingDraft.start(
        lodging.copyWith(pricePerNight: 1e13),
        checkIn: checkIn,
        checkOut: checkOut,
      ).withAvailability(3);
      expect(draft.fitsPriceLimit, isFalse);
      expect(draft.canSubmit, isFalse);
    });
  });

  test('display facts', () {
    final facts = LodgingDetailFacts(
      lodging.copyWith(
        type: 'guest_house',
        city: 'Jinja',
        country: '',
        ratingsCount: 1,
        averageRating: 4.25,
        description: 'Short',
        hostId: 9,
      ),
    );
    expect(facts.category, 'Guesthouse');
    expect(facts.location, 'Jinja');
    expect(facts.price, 'USD 80 / night');
    expect(facts.rating, '★ 4.3 · 1 review');
    expect(facts.descriptionCollapses, isFalse);
    expect(LodgingDetailFacts.hostedBy(facts.lodging, 9), isTrue);
    expect(LodgingDetailFacts.hostedBy(facts.lodging, null), isFalse);
    expect(
      const LodgingDetailFacts(Lodging(id: 'x', title: 'X')).price,
      'Price on request',
    );
  });

  test('initial stay uses searched dates only while they are valid', () {
    final now = DateTime(2026, 12, 18, 15);
    final today = DateTime(2026, 12, 18);
    expect(
      initialStayDates(null, null, now),
      DateTimeRange(start: today, end: DateTime(2026, 12, 19)),
    );
    expect(
      initialStayDates(checkIn, checkOut, now),
      DateTimeRange(start: checkIn, end: checkOut),
    );
    expect(
      initialStayDates(DateTime(2026, 12, 1), checkIn, now),
      DateTimeRange(start: today, end: checkIn),
    );
    expect(
      initialStayDates(checkIn, checkIn, now),
      DateTimeRange(start: checkIn, end: DateTime(2026, 12, 21)),
    );
  });

  group('controller', () {
    late _Lodgings repository;
    final stay = DateTimeRange(start: checkIn, end: checkOut);

    setUp(() => repository = _Lodgings());

    test('loads the lodging, then its inventory', () async {
      when(
        () => repository.fetchLodgingDetail('l1'),
      ).thenAnswer((_) async => lodging);
      when(() => repository.fetchInventory('l1', checkIn, checkOut)).thenAnswer(
        (_) async => const LodgingInventory(availableRooms: 3, rooms: {}),
      );
      final controller = LodgingDetailController('l1', repository, dates: stay);

      await controller.load();
      await pumpEventQueue();

      expect(controller.state.lodging, lodging);
      expect(controller.state.inventory?.availableRooms, 3);
      expect(controller.state.inventoryLoading, isFalse);
    });

    test('a newer inventory check wins over a slower older one', () async {
      final older = Completer<LodgingInventory>();
      final later = DateTimeRange(start: checkOut, end: DateTime(2026, 12, 25));
      when(
        () => repository.fetchInventory('l1', checkIn, checkOut),
      ).thenAnswer((_) => older.future);
      when(
        () => repository.fetchInventory('l1', later.start, later.end),
      ).thenAnswer(
        (_) async => const LodgingInventory(availableRooms: 1, rooms: {}),
      );
      final controller = LodgingDetailController('l1', repository, dates: stay);

      final first = controller.loadInventory();
      expect(await controller.loadInventory(later), isNotNull);
      older.complete(const LodgingInventory(availableRooms: 9, rooms: {}));

      expect(await first, isNull);
      expect(controller.state.dates, later);
      expect(controller.state.inventory?.availableRooms, 1);
    });

    test('a failed check reports a message and returns null', () async {
      when(
        () => repository.fetchInventory('l1', checkIn, checkOut),
      ).thenThrow(const FormatException('Could not check room availability.'));
      final controller = LodgingDetailController('l1', repository, dates: stay);

      expect(await controller.loadInventory(), isNull);
      expect(
        controller.state.inventoryError,
        'Could not check room availability.',
      );
    });
  });
}
