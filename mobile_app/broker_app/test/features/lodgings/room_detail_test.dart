import 'package:broker_app/data/models/lodging_room.dart';
import 'package:broker_app/features/lodgings/screens/room_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'room plans show supplied details and carry dates and room quantity into booking',
    (tester) async {
      final today = DateUtils.dateOnly(DateTime.now());
      final dates = DateTimeRange(
        start: today.add(const Duration(days: 2)),
        end: today.add(const Duration(days: 5)),
      );
      DateTimeRange? bookedDates;
      int? bookedRooms;
      await tester.pumpWidget(
        MaterialApp(
          home: RoomDetailScreen(
            room: const LodgingRoom(
              id: 'double',
              name: 'Garden double',
              roomType: 'Double',
              bedType: 'Queen bed',
              capacity: 2,
              quantity: 4,
              price: 1234.55,
              currency: 'USD',
              isAvailable: true,
              description: 'A private room facing the garden.',
            ),
            initialDates: dates,
            loadAvailability: (_) async => 3,
            onReserveStay: (selected, rooms) async {
              bookedDates = selected;
              bookedRooms = rooms;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('More rooms'));
      await tester.tap(find.byTooltip('More rooms'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('USD 7,407.30'));
      expect(find.text('USD 7,407.30'), findsOneWidget);
      expect(find.text('Room subtotal · excluding taxes'), findsOneWidget);
      expect(
        find.text(
          'Taxes are not included. Confirm any applicable taxes with the host before paying.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Book this Room'));
      await tester.pumpAndSettle();
      expect(bookedDates, dates);
      expect(bookedRooms, 2);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('sold-out room plans cannot start a booking', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: RoomDetailScreen(
          room: const LodgingRoom(
            id: 'sold',
            name: 'Suite',
            price: 100000,
            currency: 'UGX',
          ),
          loadAvailability: (_) async => 0,
          onReserveStay: (_, __) async => fail('Sold-out room booked'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Book this Room'),
          )
          .onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });
  for (final brightness in Brightness.values) {
    testWidgets('room details and booking fit enlarged text in $brightness', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var booked = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: RoomDetailScreen(
            room: const LodgingRoom(
              id: 'room',
              name: 'Garden suite with a private terrace',
              price: 175000.50,
              currency: 'UGX',
              capacity: 3,
              roomType: 'Presidential garden suite',
              bedType: 'King size double bed',
              description: 'A peaceful stay with garden views.',
              features: ['wifi', 'private bathroom'],
            ),
            onBookPressed: () => booked++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Book this Room'));
      expect(booked, 1);
      await tester.scrollUntilVisible(
        find.text('Room Features'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('private bathroom'), findsOneWidget);
    });
  }
}
