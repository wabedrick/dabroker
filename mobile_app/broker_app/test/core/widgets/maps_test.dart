import 'dart:async';
import 'package:broker_app/core/maps/listing_map.dart';
import 'package:broker_app/core/maps/listing_location_map.dart';
import 'package:broker_app/core/maps/map_support.dart';
import 'package:broker_app/core/providers/location_provider.dart';
import 'package:broker_app/core/widgets/listing_wizard_steps.dart';
import 'package:broker_app/core/widgets/location_picker_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart' show Position;
import 'package:latlong2/latlong.dart';
import 'package:mocktail/mocktail.dart';
import '../../support/location_platform.dart';
import '../../support/map_tiles.dart';

class _Tile extends Mock implements TileImage {}

void main() {
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pump();
    await tester.pumpAndSettle();
  }

  late TestLocationPlatform location;
  setUp(() => location = TestLocationPlatform());
  Future<void> open(
    WidgetTester tester,
    Widget child, {
    Brightness brightness = Brightness.light,
    double scale = 1,
    Future<List<Location>> Function(String)? geocode,
    Future<bool> Function(Uri)? launch,
  }) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mapTileProviderFactoryProvider.overrideWithValue(
            () => TestMapTiles(),
          ),
          locationPlatformProvider.overrideWithValue(location),
          if (geocode != null)
            locationGeocoderProvider.overrideWithValue(geocode),
          if (launch != null) mapLinkLauncherProvider.overrideWithValue(launch),
        ],
        child: MaterialApp(
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xff075e4b),
              brightness: brightness,
            ),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: child,
        ),
      ),
    );
    await settle(tester);
  }

  test(
    'map coordinates accept zero and reject missing, nonfinite and impossible positions',
    () {
      expect(validMapCoordinates(0, 0), isTrue);
      expect(validMapCoordinates(0, 32), isTrue);
      for (final lat in [null, double.nan, double.infinity, 91.0, -91.0]) {
        expect(validMapCoordinates(lat, 32), isFalse);
      }
      expect(validMapCoordinates(1, 181), isFalse);
      expect(mapCoordinateError('', '', latitude: true), isNull);
      expect(mapCoordinateError('', '32', latitude: true), isNotNull);
      expect(mapCoordinateError('NaN', '32', latitude: true), isNotNull);
      expect(mapCoordinateError('0', '0', latitude: true), isNull);
    },
  );
  for (final brightness in Brightness.values) {
    testWidgets(
      'map preview, controls, pagination and updates fit large text: $brightness',
      (tester) async {
        var opened = 0, loaded = 0;
        final listing = MapListing(
          id: 'home',
          title: 'Kampala home with a very long title',
          price: 'UGX 750,000 / month',
          point: const LatLng(.3, 32.5),
          onOpen: () => opened++,
        );
        await open(
          tester,
          Scaffold(
            body: ListingMap(
              listings: [listing],
              hasMore: true,
              onLoadMore: () => loaded++,
            ),
          ),
          brightness: brightness,
          scale: 2,
        );
        await tester.tap(find.byTooltip(listing.title));
        await settle(tester);
        expect(find.text('View details →'), findsOneWidget);
        await tester.tap(find.text('View details →'));
        expect(opened, 1);
        await tester.tap(find.byTooltip('Zoom in'));
        await tester.tap(find.byTooltip('Fit all listings'));
        await tester.tap(find.text('Load more listings'));
        expect(loaded, 1);
        // Reuse the same map state with a different result set: stale cards must go.
        await open(
          tester,
          Scaffold(
            body: ListingMap(
              listings: [
                MapListing(
                  id: 'new',
                  title: 'Entebbe home',
                  price: 'UGX 900,000',
                  point: const LatLng(.1, 32.4),
                  onOpen: () {},
                ),
              ],
            ),
          ),
          brightness: brightness,
          scale: 2,
        );
        expect(find.text('View details →'), findsNothing);
        final camera = tester
            .widget<FlutterMap>(find.byType(FlutterMap))
            .mapController!
            .camera;
        expect(camera.center.latitude, closeTo(.1, .01));
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'viewport search preserves the camera while external filters refit it',
    (tester) async {
      LatLngBounds? searched;
      MapListing entry(String id, LatLng point) => MapListing(
        id: id,
        title: id,
        price: 'UGX 500K',
        point: point,
        onOpen: () {},
      );
      var results = [entry('first', const LatLng(.3, 32.5))];
      var cameraKey = 'nearby';
      late StateSetter change;
      await open(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            change = setState;
            return Scaffold(
              body: ListingMap(
                cameraKey: cameraKey,
                listings: results,
                onSearchArea: (bounds) {
                  searched = bounds;
                  setState(() {
                    cameraKey = 'viewport';
                    results = [entry('new', const LatLng(.51, 32.71))];
                  });
                },
              ),
            );
          },
        ),
      );
      final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
      map.mapController!.move(const LatLng(.5, 32.7), 12);
      map.options.onPositionChanged!(map.mapController!.camera, true);
      await tester.pump();
      await tester.tap(find.text('Search this area'));
      await settle(tester);
      expect(searched!.contains(const LatLng(.5, 32.7)), isTrue);
      expect(map.mapController!.camera.center.latitude, closeTo(.5, .00001));
      expect(map.mapController!.camera.zoom, 12);
      change(() {
        cameraKey = 'another destination';
        results = [entry('elsewhere', const LatLng(.1, 32.4))];
      });
      await settle(tester);
      expect(map.mapController!.camera.center.latitude, closeTo(.1, .00001));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('coincident pins let users choose either listing', (
    tester,
  ) async {
    var selected = '';
    await open(
      tester,
      Scaffold(
        body: ListingMap(
          listings: [
            for (final id in ['First home', 'Second home'])
              MapListing(
                id: id,
                title: id,
                price: 'UGX 500K',
                point: const LatLng(.3, 32.5),
                onOpen: () => selected = id,
              ),
          ],
        ),
      ),
      scale: 2,
    );
    await tester.tap(find.byTooltip('Listings at this location'));
    await settle(tester);
    expect(find.text('Choose a listing'), findsOneWidget);
    await tester.tap(find.text('Second home'));
    await settle(tester);
    await tester.tap(find.text('View details →'));
    expect(selected, 'Second home');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'failed map tiles offer retry and ignore an old failure after retry',
    (tester) async {
      await open(
        tester,
        Scaffold(
          body: ListingMap(
            listings: [
              MapListing(
                id: '1',
                title: 'Home',
                price: 'UGX 500K',
                point: const LatLng(.3, 32.5),
                onOpen: () {},
              ),
            ],
          ),
        ),
      );
      final oldFailure = tester
          .widget<TileLayer>(find.byType(TileLayer))
          .errorTileCallback!;
      oldFailure(_Tile(), StateError('offline'), StackTrace.current);
      await tester.pump();
      await tester.pump();
      expect(find.text('Map tiles unavailable'), findsOneWidget);
      await tester.tap(find.text('Retry map'));
      await settle(tester);
      oldFailure(_Tile(), StateError('late'), StackTrace.current);
      await tester.pump();
      await tester.pump();
      expect(find.text('Map tiles unavailable'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'a place can be searched and confirmed without the phone\'s location',
    (tester) async {
      LatLng? result;
      await open(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await Navigator.of(context).push<LatLng>(
                  MaterialPageRoute(
                    builder: (_) => const LocationPickerScreen(),
                  ),
                );
              },
              child: const Text('Pick location'),
            ),
          ),
        ),
        geocode: (_) async => [
          Location(latitude: 0, longitude: 32.5, timestamp: DateTime(2026)),
        ],
      );
      await tester.tap(find.text('Pick location'));
      await settle(tester);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Confirm location'),
            )
            .onPressed,
        isNull,
      );
      expect(location.permissionRequests, 0);
      expect(location.positionRequests, 0);
      await tester.enterText(find.byType(TextField), 'Kampala');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);
      await tester.tap(find.text('Confirm location'));
      await settle(tester);
      expect(result?.latitude, 0);
      expect(result?.longitude, 32.5);
      expect(location.positionRequests, 0);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('the phone\'s area moves the map but is never taken as the pin', (
    tester,
  ) async {
    final latitude = TextEditingController();
    final longitude = TextEditingController();
    addTearDown(latitude.dispose);
    addTearDown(longitude.dispose);
    location.locate = () async => testPosition(latitude: 1, longitude: 33);
    await open(
      tester,
      Scaffold(
        body: ListingCoordinateFields(
          latitude: latitude,
          longitude: longitude,
          onEdited: () {},
        ),
      ),
    );
    await tester.tap(find.text('Start near me'));
    await settle(tester);
    final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
    expect(map.mapController!.camera.center.latitude, closeTo(1, .00001));
    FilledButton confirm() => tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Confirm location'),
    );
    expect(confirm().onPressed, isNull);
    expect(latitude.text, isEmpty);
    map.mapController!.move(const LatLng(1.01, 33.02), 17);
    map.options.onPositionChanged!(map.mapController!.camera, true);
    await tester.pump();
    confirm().onPressed!();
    await settle(tester);
    expect(double.parse(latitude.text), closeTo(1.01, .00001));
    expect(double.parse(longitude.text), closeTo(33.02, .00001));
    expect(tester.takeException(), isNull);
  });
  testWidgets('manual pin movement wins over a late GPS response', (
    tester,
  ) async {
    final pending = Completer<Position>();
    location.locate = () => pending.future;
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
    await tester.pump();
    await tester.tap(find.byTooltip('Show my area'));
    await tester.pump();
    expect(location.positionRequests, 1);
    final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
    map.mapController!.move(const LatLng(.2, 32.6), 14);
    map.options.onPositionChanged!(map.mapController!.camera, true);
    pending.complete(testPosition(latitude: 1));
    await settle(tester);
    expect(map.mapController!.camera.center.latitude, closeTo(.2, .00001));
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'detail maps expose fullscreen and validated directions with failure feedback',
    (tester) async {
      Uri? launched;
      await open(
        tester,
        const Scaffold(
          body: SingleChildScrollView(
            child: ListingLocationMap(
              latitude: 0,
              longitude: 32.5,
              title: 'Equator stay',
            ),
          ),
        ),
        scale: 2,
        launch: (uri) async {
          launched = uri;
          return false;
        },
      );
      await tester.tap(find.text('Directions'));
      await settle(tester);
      expect(launched?.queryParameters['destination'], '0.0,32.5');
      expect(
        find.text('Could not open the map. Please try again.'),
        findsOneWidget,
      );
      await tester.tap(find.text('View map'));
      await settle(tester);
      expect(find.text('Equator stay'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
