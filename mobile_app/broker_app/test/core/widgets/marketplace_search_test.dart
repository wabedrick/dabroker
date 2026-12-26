import 'dart:io';
import 'dart:ui' as ui;

import 'package:broker_app/core/widgets/marketplace_search.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final brightness in Brightness.values) {
    testWidgets(
      'stay search keeps dates and nearby selection as a draft: $brightness',
      (tester) async {
        tester.view.physicalSize = const Size(320, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        MarketplaceSearchSelection? result;
        var start = DateUtils.dateOnly(
          DateTime.now(),
        ).add(const Duration(days: 5));
        // Flutter's picker adds the year to a start date only when the stay
        // crosses New Year, which the wide test font cannot fit at this width.
        if (start.add(const Duration(days: 3)).year != start.year) {
          start = DateTime(start.year + 1, 1, 2);
        }
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xff075e4b),
                brightness: brightness,
              ),
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    result =
                        await showModalBottomSheet<MarketplaceSearchSelection>(
                          context: context,
                          isScrollControlled: true,
                          useSafeArea: true,
                          builder: (_) => MarketplaceSearchSheet(
                            isStay: true,
                            initial: MarketplaceSearchSelection(
                              checkIn: start,
                              checkOut: start.add(const Duration(days: 3)),
                              guests: 2,
                            ),
                            locate: () async =>
                                (latitude: 0.3, longitude: 32.5),
                          ),
                        );
                  },
                  child: const Text('Open search'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open search'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Dates'));
        await tester.tap(find.text('Dates'));
        await tester.pumpAndSettle();
        expect(find.byType(DateRangePickerDialog), findsOneWidget);
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.byType(MarketplaceSearchSheet), findsOneWidget);
        await tester.ensureVisible(find.text('Use my location'));
        await tester.tap(find.text('Use my location'));
        await tester.pumpAndSettle();
        expect(result, isNull);
        await tester.ensureVisible(find.byTooltip('More guests'));
        await tester.tap(find.byTooltip('More guests'));
        await tester.ensureVisible(find.text('Search stays'));
        await tester.tap(find.text('Search stays'));
        await tester.pumpAndSettle();
        expect(result?.latitude, 0.3);
        expect(result?.longitude, 32.5);
        expect(result?.guests, 3);
        expect(result?.checkIn, start);
        expect(result?.checkOut, start.add(const Duration(days: 3)));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'location failure permits keyword search and recent history can be cleared',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'search_history_properties': ['Kampala'],
        'search_history_stays': ['Entebbe'],
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MarketplaceSearchSheet(
              initial: const MarketplaceSearchSelection(),
              isStay: false,
              locate: () async => null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Kampala'), findsOneWidget);
      expect(find.text('Entebbe'), findsNothing);
      await tester.tap(find.text('Use my location'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Location is unavailable'), findsOneWidget);
      await tester.tap(find.text('Kampala'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Kampala',
      );
      expect(find.textContaining('Location is unavailable'), findsNothing);
      await tester.tap(find.text('Clear history'));
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('search_history_properties'), isNull);
      expect(prefs.getStringList('search_history_stays'), ['Entebbe']);
      expect(tester.takeException(), isNull);
    },
  );

  // Opt-in artifacts for visual review, excluded from the repository.
  testWidgets('search surfaces fit narrow screens with long selections', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final brightness in Brightness.values) {
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xff075e4b),
              brightness: brightness,
            ),
          ),
          home: RepaintBoundary(
            key: key,
            child: Scaffold(
              body: Column(
                children: [
                  const SizedBox(height: 32),
                  const ListTile(title: Text('Properties')),
                  MarketplaceSearchBar(
                    title: 'Kampala and surrounding neighbourhoods',
                    summary: 'Rent · Monthly prices · UGX',
                    onSearch: () {},
                    onFilters: () {},
                    filterTooltip: 'Filter properties',
                    filtersActive: true,
                    onClear: () {},
                  ),
                  const SizedBox(height: 32),
                  const ListTile(title: Text('Lodgings')),
                  MarketplaceSearchBar(
                    title: 'Where would you like to stay?',
                    summary: 'Any dates · 2 guests',
                    onSearch: () {},
                    onFilters: () {},
                    filterTooltip: 'Filter lodgings',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (const bool.fromEnvironment('SEARCH_PREVIEW')) {
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(
            '.dart_tool/search_${brightness.name}.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
    }
  });
}
