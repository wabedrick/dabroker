import 'dart:async';

import 'package:broker_app/core/maps/listing_map.dart';
import 'package:broker_app/core/maps/map_support.dart';
import 'package:broker_app/core/providers/location_provider.dart';
import 'package:broker_app/core/widgets/location_picker_screen.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:latlong2/latlong.dart';

import '../../support/location_platform.dart';
import '../../support/map_tiles.dart';

void main() {
  Future<void> open(
    WidgetTester tester,
    Widget child, {
    TestLocationPlatform? location,
    Future<List<Location>> Function(String)? geocode,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mapTileProviderFactoryProvider.overrideWithValue(
            () => TestMapTiles(),
          ),
          if (location != null)
            locationPlatformProvider.overrideWithValue(location),
          if (geocode != null)
            locationGeocoderProvider.overrideWithValue(geocode),
        ],
        child: MaterialApp(home: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  MapListing entry(String id) => MapListing(
    id: id,
    title: id,
    price: 'UGX 500K',
    point: const LatLng(.3, 32.5),
    onOpen: () {},
  );

  testWidgets('manual pin movement keeps the map widget intact', (
    tester,
  ) async {
    await open(
      tester,
      const LocationPickerScreen(initialLatitude: .3, initialLongitude: 32.5),
    );
    final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
    map.mapController!.move(const LatLng(.4, 32.6), 16);
    map.options.onPositionChanged!(map.mapController!.camera, true);
    await tester.pumpAndSettle();
    expect(
      identical(map, tester.widget<FlutterMap>(find.byType(FlutterMap))),
      isTrue,
    );
  });

  testWidgets(
    'manual pin can be confirmed before an older GPS request finishes',
    (tester) async {
      final pending = Completer<Position>();
      final location = TestLocationPlatform()..locate = () => pending.future;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mapTileProviderFactoryProvider.overrideWithValue(
              () => TestMapTiles(),
            ),
            locationPlatformProvider.overrideWithValue(location),
          ],
          child: const MaterialApp(home: LocationPickerScreen()),
        ),
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.tap(find.byTooltip('Show my area'));
      await tester.pump();
      final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
      map.mapController!.move(const LatLng(.4, 32.6), 16);
      map.options.onPositionChanged!(map.mapController!.camera, true);
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Confirm location'),
            )
            .onPressed,
        isNotNull,
      );
      pending.complete(testPosition(latitude: 1));
      await tester.pumpAndSettle();
      expect(map.mapController!.camera.center.latitude, closeTo(.4, .00001));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'changed filters refit even when listing coordinates are unchanged',
    (tester) async {
      final listings = [entry('Home')];
      Widget screen(String key) => Scaffold(
        body: ListingMap(cameraKey: key, listings: listings),
      );
      await open(tester, screen('first'));
      final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
      map.mapController!.move(const LatLng(2, 34), 10);
      map.options.onPositionChanged!(map.mapController!.camera, true);
      await tester.pump();
      await open(tester, screen('new filters'));
      expect(map.mapController!.camera.center.latitude, closeTo(.3, .00001));
    },
  );

  testWidgets('zoom controls enable an explicit viewport search', (
    tester,
  ) async {
    LatLngBounds? bounds;
    await open(
      tester,
      Scaffold(
        body: ListingMap(
          listings: [entry('Home')],
          onSearchArea: (value) => bounds = value,
        ),
      ),
    );
    await tester.tap(find.byTooltip('Zoom out'));
    await tester.pumpAndSettle();
    expect(find.text('Search this area'), findsOneWidget);
    await tester.tap(find.text('Search this area'));
    await tester.pumpAndSettle();
    expect(bounds, isNotNull);
    expect(bounds!.contains(const LatLng(.3, 32.5)), isTrue);
  });

  testWidgets('large coincident listing chooser remains scrollable', (
    tester,
  ) async {
    await open(
      tester,
      Scaffold(
        body: ListingMap(listings: List.generate(100, (i) => entry('Home $i'))),
      ),
    );
    await tester.tap(find.byTooltip('Listings at this location'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a listing'), findsOneWidget);
    expect(find.byType(ListTile).evaluate().length, lessThan(20));
    expect(find.text('Home 99'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Home 40'),
      400,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
      maxScrolls: 30,
    );
    expect(find.text('Home 40'), findsOneWidget);
  });

  testWidgets(
    'an old place lookup cannot clear the busy state of its replacement',
    (tester) async {
      final first = Completer<List<Location>>();
      final second = Completer<List<Location>>();
      await open(
        tester,
        const LocationPickerScreen(initialLatitude: .3, initialLongitude: 32.5),
        geocode: (query) => query == 'First' ? first.future : second.future,
      );
      await tester.enterText(find.byType(TextField), 'First');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
      map.mapController!.move(const LatLng(.4, 32.6), 16);
      map.options.onPositionChanged!(map.mapController!.camera, true);
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'Second');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      first.complete([
        Location(latitude: 1, longitude: 33, timestamp: DateTime(2026)),
      ]);
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      expect(map.mapController!.camera.center.latitude, closeTo(.4, .00001));
      second.complete([
        Location(latitude: .5, longitude: 32.7, timestamp: DateTime(2026)),
      ]);
      await tester.pumpAndSettle();
      expect(map.mapController!.camera.center.latitude, closeTo(.5, .00001));
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('picker footer can scroll on short screens with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await open(
      tester,
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 360),
          textScaler: TextScaler.linear(2),
        ),
        child: const LocationPickerScreen(
          initialLatitude: .3,
          initialLongitude: 32.5,
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Confirm location'));
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Confirm location'),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('map preview thumbnails decode to their physical slot', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(960, 1800);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await open(
      tester,
      Scaffold(
        body: ListingMap(
          listings: [
            MapListing(
              id: 'home',
              title: 'Home',
              price: 'UGX 500K',
              point: const LatLng(.3, 32.5),
              onOpen: () {},
              imageUrl: 'https://example.test/photo.png',
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.byTooltip('Home'));
    await tester.pumpAndSettle();
    final photo = tester.widget<CachedNetworkImage>(
      find.byType(CachedNetworkImage),
    );
    expect(photo.memCacheWidth, 192);
    // Keep the source aspect ratio when decoding landscape/portrait photos.
    expect(photo.memCacheHeight, isNull);
    expect(tester.takeException(), isNull);
  });
}
