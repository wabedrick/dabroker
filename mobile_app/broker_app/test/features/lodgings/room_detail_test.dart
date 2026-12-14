import 'package:broker_app/data/models/lodging_room.dart';
import 'package:broker_app/features/lodgings/screens/room_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
