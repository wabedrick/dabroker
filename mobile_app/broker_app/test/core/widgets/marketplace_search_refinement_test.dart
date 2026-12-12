import 'dart:async';

import 'package:broker_app/core/widgets/marketplace_search.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:geocoding/geocoding.dart';

void main() {
  MarketplaceSearchSelection? selected;
  setUp(() {
    selected = null;
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> open(
    WidgetTester tester, {
    Future<({double latitude, double longitude})?> Function()? locate,
    MarketplaceSearchSelection initial = const MarketplaceSearchSelection(),
    Future<List<Location>> Function(String)? geocode,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  selected =
                      await showModalBottomSheet<MarketplaceSearchSelection>(
                        context: context,
                        isScrollControlled: true,
                        builder: (_) => MarketplaceSearchSheet(
                          initial: initial,
                          isStay: true,
                          locate: locate ?? () async => null,
                          geocode: geocode ?? locationFromAddress,
                        ),
                      );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> submit(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Search stays'));
    await tester.tap(find.text('Search stays'));
    await tester.pumpAndSettle();
  }

  testWidgets('typing keeps unrelated search controls intact', (tester) async {
    await open(tester);
    final chip = tester.widget(
      find.widgetWithText(ChoiceChip, 'Name or keyword'),
    );
    await tester.enterText(find.byType(TextField), 'Kampala');
    await tester.pump();
    expect(
      identical(
        chip,
        tester.widget(find.widgetWithText(ChoiceChip, 'Name or keyword')),
      ),
      isTrue,
    );
    expect(selected, isNull);
  });

  testWidgets('area lookup chooses a valid result and commits once', (
    tester,
  ) async {
    var calls = 0;
    await open(
      tester,
      geocode: (query) async {
        calls++;
        expect(query, 'Kampala');
        return [
          Location(
            latitude: double.nan,
            longitude: 32.5,
            timestamp: DateTime(2026),
          ),
          Location(latitude: .3, longitude: 32.5, timestamp: DateTime(2026)),
        ];
      },
    );
    await tester.tap(find.text('Search an area'));
    await tester.enterText(find.byType(TextField), 'Kampala');
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Search stays'),
    );
    button.onPressed!();
    button.onPressed!();
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(selected?.latitude, .3);
    expect(selected?.query, 'Kampala');
    expect(
      (await SharedPreferences.getInstance()).getStringList(
        'search_history_stays',
      ),
      ['Kampala'],
    );
  });

  testWidgets('invalid area results allow a keyword retry', (tester) async {
    await open(
      tester,
      geocode: (_) async => [
        Location(latitude: 91, longitude: 32.5, timestamp: DateTime(2026)),
      ],
    );
    await tester.tap(find.text('Search an area'));
    await tester.enterText(find.byType(TextField), 'Garden lodge');
    await submit(tester);
    expect(selected, isNull);
    expect(find.textContaining('Area not found'), findsOneWidget);
    await tester.ensureVisible(find.text('Name or keyword'));
    await tester.tap(find.text('Name or keyword'));
    await submit(tester);
    expect(selected?.query, 'Garden lodge');
    expect(selected?.latitude, isNull);
  });

  testWidgets('area timeout never applies its late result', (tester) async {
    final pending = Completer<List<Location>>();
    await open(tester, geocode: (_) => pending.future);
    await tester.tap(find.text('Search an area'));
    await tester.enterText(find.byType(TextField), 'Entebbe');
    await tester.ensureVisible(find.text('Search stays'));
    await tester.tap(find.text('Search stays'));
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(find.textContaining('Area not found'), findsOneWidget);
    await tester.ensureVisible(find.text('Name or keyword'));
    await tester.tap(find.text('Name or keyword'));
    await submit(tester);
    pending.complete([
      Location(latitude: .3, longitude: 32.5, timestamp: DateTime(2026)),
    ]);
    await tester.pumpAndSettle();
    expect(selected?.query, 'Entebbe');
    expect(selected?.latitude, isNull);
  });

  testWidgets('dismissed area lookup cannot navigate or save history', (
    tester,
  ) async {
    final pending = Completer<List<Location>>();
    await open(tester, geocode: (_) => pending.future);
    await tester.tap(find.text('Search an area'));
    await tester.enterText(find.byType(TextField), 'Entebbe');
    await tester.ensureVisible(find.text('Search stays'));
    await tester.tap(find.text('Search stays'));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    pending.complete([
      Location(latitude: .3, longitude: 32.5, timestamp: DateTime(2026)),
    ]);
    await tester.pumpAndSettle();
    expect(find.byType(MarketplaceSearchSheet), findsNothing);
    expect(selected, isNull);
    expect(
      (await SharedPreferences.getInstance()).getStringList(
        'search_history_stays',
      ),
      isNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('reopening an area keeps its mode without another lookup', (
    tester,
  ) async {
    await open(
      tester,
      initial: const MarketplaceSearchSelection(
        query: 'Kampala',
        latitude: .3,
        longitude: 32.5,
      ),
      geocode: (_) async => throw StateError('Unexpected geocoding'),
    );
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Search an area'))
          .selected,
      isTrue,
    );
    await submit(tester);
    expect(selected?.latitude, .3);
  });

  testWidgets('past stay dates are rejected before searching', (tester) async {
    final today = DateUtils.dateOnly(DateTime.now());
    await open(
      tester,
      initial: MarketplaceSearchSelection(
        checkIn: today.subtract(const Duration(days: 1)),
        checkOut: today,
      ),
    );
    await submit(tester);
    expect(
      find.textContaining('Choose check-in today or later'),
      findsOneWidget,
    );
    expect(selected, isNull);
  });

  testWidgets('guest controls respect the backend search limit', (
    tester,
  ) async {
    await open(tester, initial: const MarketplaceSearchSelection(guests: 1000));
    expect(
      tester
          .widget<IconButton>(
            find.byWidgetPredicate(
              (w) => w is IconButton && w.tooltip == 'More guests',
            ),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('invalid nearby coordinates never enter the draft', (
    tester,
  ) async {
    await open(
      tester,
      locate: () async => (latitude: double.nan, longitude: 32.5),
    );
    await tester.tap(find.text('Use my location'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Location is unavailable'), findsOneWidget);
    expect(selected, isNull);
  });

  testWidgets('can cancel a pending nearby search without committing it', (
    tester,
  ) async {
    final pending = Completer<({double latitude, double longitude})?>();
    await open(tester, locate: () => pending.future);
    await tester.tap(find.text('Use my location'));
    await tester.pump();
    try {
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (w) => w is IconButton && w.tooltip == 'Close search',
              ),
            )
            .onPressed,
        isNotNull,
      );
      await tester.tap(find.byTooltip('Close search'));
      await tester.pumpAndSettle();
      expect(find.byType(MarketplaceSearchSheet), findsNothing);
    } finally {
      pending.complete((latitude: .3, longitude: 32.5));
      await tester.pumpAndSettle();
    }
    expect(selected, isNull);
    expect(
      (await SharedPreferences.getInstance()).getStringList(
        'search_history_stays',
      ),
      isNull,
    );
    expect(tester.takeException(), isNull);
  });
}
