import 'dart:async';
import 'package:broker_app/core/providers/location_provider.dart';
import '../../support/location_platform.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:broker_app/core/widgets/marketplace_search.dart';

import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/widgets/browse_controls.dart';
import 'package:broker_app/core/widgets/browse_listing_card.dart';
import 'package:broker_app/features/saved_listings/widgets/saved_listing_button.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/lodgings/providers/lodging_list_provider.dart';
import 'package:broker_app/features/lodgings/screens/lodging_list_screen.dart';
import 'package:broker_app/features/lodgings/widgets/lodging_card.dart';
import 'package:broker_app/features/properties/screens/property_list_screen.dart';
import 'package:broker_app/features/properties/models/property_query_params.dart';
import 'package:broker_app/features/properties/providers/property_list_provider.dart';
import 'package:broker_app/features/saved_listings/screens/saved_listings_screen.dart';
import 'package:broker_app/features/auth/screens/login_screen.dart';
import 'package:broker_app/features/properties/widgets/property_card.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Client extends Mock implements DioClient {}

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth([User? user])
    : super(AuthState(user: user, isAuthenticated: user != null));
  void signOutForTest() => state = AuthState();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _user = User(
  id: 1,
  name: 'Tester',
  preferredRole: 'buyer',
  status: 'active',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);
const _property = Property(
  id: 'land-1',
  title: 'Spacious land in a quiet neighbourhood near Kampala',
  type: 'land',
  category: 'rent',
  price: 999999999,
  currency: 'UGX',
  size: 2,
  sizeUnit: 'acres',
  city: 'Kampala',
  metadata: {
    'bedrooms': 4,
    'bathrooms': 2,
    'tenure': 'mailo',
    'owner_identity_verified': true,
  },
);
const _lodging = Lodging(
  id: 'stay-1',
  title: 'A peaceful lakeside lodge with beautiful gardens',
  type: 'lodge',
  city: 'Entebbe',
  country: 'Uganda',
  pricePerNight: 250000,
  currency: 'UGX',
  maxGuests: 4,
  amenities: ['wifi', 'parking'],
  stayQuote: {'total': '750000.00', 'currency': 'UGX', 'nights': 3},
);

Map<String, dynamic> _page([int page = 1]) => {
  'data': [],
  'meta': {'current_page': page, 'last_page': 2, 'per_page': 15, 'total': 20},
  'links': <String, dynamic>{},
};

void main() {
  late Dio dio;
  late _Client client;
  late _Auth auth;
  late List<RequestOptions> requests;
  late TestLocationPlatform location;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    location = TestLocationPlatform();
    dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'));
    client = _Client();
    when(() => client.dio).thenReturn(dio);
    auth = _Auth();
    requests = [];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: _page(
                int.tryParse('${options.queryParameters['page']}') ?? 1,
              ),
            ),
          );
        },
      ),
    );
  });

  Future<void> open(
    WidgetTester tester,
    Widget child, {
    double width = 320,
    double scale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((ref) => auth),
          dioClientProvider.overrideWithValue(client),
          locationPlatformProvider.overrideWithValue(location),
        ],
        child: MaterialApp(
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xff075e4b),
              brightness: brightness,
            ),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: child,
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('property browsing starts with rent and reset returns to rent', (
    tester,
  ) async {
    await open(tester, const PropertyListScreen());
    final container = ProviderScope.containerOf(
      tester.element(find.byType(PropertyListScreen)),
    );
    expect(container.read(propertyListProvider).params.category, 'rent');
    expect(find.widgetWithText(BrowseFilterChip, 'All'), findsNothing);
    expect(
      tester
          .widget<BrowseFilterChip>(
            find.widgetWithText(BrowseFilterChip, 'For rent'),
          )
          .selected,
      isTrue,
    );
    expect(
      requests
          .firstWhere((r) => r.path == '/properties')
          .queryParameters['category'],
      'rent',
    );
    await tester.tap(find.byType(MarketplaceSearchBar));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, 'Buy or rent'), findsNothing);
    await tester.ensureVisible(find.text('Reset search and filters'));
    await tester.tap(find.text('Reset search and filters'));
    await tester.pumpAndSettle();
    expect(container.read(propertyListProvider).params.category, 'rent');
    await tester.ensureVisible(find.widgetWithText(BrowseFilterChip, 'Land'));
    await tester.tap(find.widgetWithText(BrowseFilterChip, 'Land'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(MarketplaceSearchBar));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, 'Buy or rent'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Land tab filters results and clears when switching tabs', (
    tester,
  ) async {
    await open(tester, const PropertyListScreen(), width: 600);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(PropertyListScreen)),
    );
    final notifier = container.read(propertyListProvider.notifier);
    final initial = const PropertyQueryParams(
      type: 'house',
      category: 'sale',
      search: 'Kampala',
      priceMax: 500000000,
      amenities: ['Parking', 'Road Access'],
    );
    final update = notifier.updateFilters(initial);
    await tester.pumpAndSettle();
    await update;

    Finder chip(String label) => find.widgetWithText(BrowseFilterChip, label);
    Future<void> select(String label) async {
      await tester.tap(chip(label));
      await tester.pumpAndSettle();
    }

    expect(chip('All'), findsNothing);
    for (final destination in ['For sale', 'For rent']) {
      await select('Land');
      final params = container.read(propertyListProvider).params;
      expect(params.type, 'land');
      expect(params.category, isNull);
      expect(params.search, 'Kampala');
      expect(params.priceMax, 500000000);
      expect(params.amenities, ['Road Access']);
      expect(tester.widget<BrowseFilterChip>(chip('Land')).selected, isTrue);
      for (final label in ['For rent', 'For sale']) {
        expect(tester.widget<BrowseFilterChip>(chip(label)).selected, isFalse);
      }
      final query = requests
          .lastWhere((r) => r.path == '/properties')
          .queryParameters;
      expect(query['type'], 'land');
      expect(query.containsKey('category'), isFalse);
      expect(query['q'], 'Kampala');

      await select(destination);
      final after = container.read(propertyListProvider).params;
      expect(after.type, isNull);
      expect(after.category, destination == 'For rent' ? 'rent' : 'sale');
      expect(tester.widget<BrowseFilterChip>(chip('Land')).selected, isFalse);
      expect(
        tester.widget<BrowseFilterChip>(chip(destination)).selected,
        isTrue,
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('property header stays intact during a favourite update', (
    tester,
  ) async {
    dio.interceptors.insert(
      0,
      InterceptorsWrapper(
        onRequest: (request, handler) {
          if (request.path != '/properties') return handler.next(request);
          handler.resolve(
            Response(
              requestOptions: request,
              data: {
                ..._page(),
                'data': [_property.toJson()],
              },
            ),
          );
        },
      ),
    );
    await open(tester, const PropertyListScreen());
    final container = ProviderScope.containerOf(
      tester.element(find.byType(PropertyListScreen)),
    );
    final header = tester.widget(find.byType(MarketplaceSearchBar));
    container
        .read(propertyListProvider.notifier)
        .updateFavoriteStatus(_property.id, true);
    await tester.pumpAndSettle();
    expect(
      identical(header, tester.widget(find.byType(MarketplaceSearchBar))),
      isTrue,
    );
    expect(
      container.read(propertyListProvider).items.single.isFavorited,
      isTrue,
    );
  });

  test(
    'unchanged or absent favourite updates do not publish feed state',
    () async {
      dio.interceptors.insert(
        0,
        InterceptorsWrapper(
          onRequest: (request, handler) {
            handler.resolve(
              Response(
                requestOptions: request,
                data: {
                  ..._page(),
                  'data': [_property.copyWith(isFavorited: false).toJson()],
                },
              ),
            );
          },
        ),
      );
      final container = ProviderContainer(
        overrides: [dioClientProvider.overrideWithValue(client)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(propertyListProvider.notifier);
      await notifier.initialize();
      final before = container.read(propertyListProvider);
      notifier.updateFavoriteStatus('missing', true);
      notifier.updateFavoriteStatus(_property.id, false);
      expect(identical(before, container.read(propertyListProvider)), isTrue);
      notifier.updateFavoriteStatus(_property.id, true);
      expect(
        container.read(propertyListProvider).items.single.isFavorited,
        isTrue,
      );
    },
  );

  testWidgets('reordered results keep each property gallery position', (
    tester,
  ) async {
    var reversed = false;
    final property = _property.copyWith(
      gallery: const [
        PropertyMedia(url: 'https://example.test/a.png'),
        PropertyMedia(url: 'https://example.test/b.png'),
      ],
    );
    final other = property.copyWith(id: 'other', title: 'Another property');
    dio.interceptors.insert(
      0,
      InterceptorsWrapper(
        onRequest: (request, handler) {
          if (request.path != '/properties') return handler.next(request);
          handler.resolve(
            Response(
              requestOptions: request,
              data: {
                ..._page(),
                'data': (reversed ? [other, property] : [property, other])
                    .map((item) => item.toJson())
                    .toList(),
                'meta': {
                  'current_page': 1,
                  'last_page': 1,
                  'per_page': 15,
                  'total': 2,
                },
              },
            ),
          );
        },
      ),
    );
    await open(tester, const PropertyListScreen(), width: 600);
    final original = find.descendant(
      of: find.byKey(ValueKey(property.id)),
      matching: find.byType(BrowseImageCarousel),
    );
    final galleryState = tester.state(original);
    await tester.drag(
      find.descendant(of: original, matching: find.byType(PageView)),
      const Offset(-600, 0),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(PropertyListScreen)),
    );
    reversed = true;
    final refreshed = container.read(propertyListProvider.notifier).refresh();
    await tester.pumpAndSettle();
    await refreshed;
    await tester.scrollUntilVisible(
      original,
      300,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(identical(galleryState, tester.state(original)), isTrue);
    expect(
      find.descendant(of: original, matching: find.text('2/2')),
      findsOneWidget,
    );
  });

  for (final isStay in [false, true]) {
    for (final mode in ['invalid', 'grouped', 'clear_cancel', 'clear_apply']) {
      testWidgets('price filter draft $mode: stay=$isStay', (tester) async {
        await open(
          tester,
          isStay ? const LodgingListScreen() : const PropertyListScreen(),
        );
        final container = ProviderScope.containerOf(
          tester.element(find.byType(isStay ? LodgingListScreen : PropertyListScreen)),
        );
        await tester.runAsync(
          () => isStay
              ? container
                    .read(lodgingListProvider.notifier)
                    .load(
                      search: 'Entebbe',
                      type: 'hotel',
                      minPrice: 50000,
                      guests: 2,
                    )
              : container
                    .read(propertyListProvider.notifier)
                    .updateFilters(
                      const PropertyQueryParams(
                        search: 'Entebbe',
                        type: 'land',
                        category: 'rent',
                        priceMin: 50000,
                      ),
                    ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byTooltip(isStay ? 'Filter lodgings' : 'Filter properties'),
        );
        await tester.pumpAndSettle();
        final endpoint = isStay ? '/lodgings' : '/properties';
        final before = requests.where((r) => r.path == endpoint).length;
        final min = find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == 'Min Price',
        );
        final max = find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == 'Max Price',
        );
        Future<void> apply() async {
          await tester.ensureVisible(find.text('Apply'));
          await tester.tap(find.text('Apply'));
          await tester.pumpAndSettle();
        }

        if (mode.startsWith('clear')) {
          await tester.ensureVisible(find.text('Clear Filters'));
          await tester.tap(find.text('Clear Filters'));
          await tester.pumpAndSettle();
          expect(requests.where((r) => r.path == endpoint).length, before);
          expect(find.text('Apply'), findsOneWidget);
          if (mode == 'clear_cancel') {
            final close = find.widgetWithIcon(IconButton, Icons.close);
            await tester.ensureVisible(close);
            await tester.tap(close);
            await tester.pumpAndSettle();
            expect(requests.where((r) => r.path == endpoint).length, before);
            expect(
              isStay
                  ? container.read(lodgingListProvider).minPrice
                  : container.read(propertyListProvider).params.priceMin,
              50000,
            );
            return;
          }
        } else {
          await tester.ensureVisible(min);
          await tester.enterText(min, mode == 'invalid' ? '200000' : '50,000');
          await tester.enterText(max, '100,000');
          if (mode == 'invalid') {
            await apply();
            expect(requests.where((r) => r.path == endpoint).length, before);
            expect(
              find.text('Maximum price must be at least the minimum price.'),
              findsOneWidget,
            );
            await tester.ensureVisible(max);
            await tester.enterText(max, '300000');
          }
        }
        await apply();
        final calls = requests.where((r) => r.path == endpoint).toList();
        expect(calls.length, before + 1);
        final query = calls.last.queryParameters;
        expect(query[isStay ? 'search' : 'q'], 'Entebbe');
        expect(
          query[isStay ? 'min_price' : 'price_min'],
          mode == 'clear_apply'
              ? null
              : mode == 'invalid'
              ? 200000
              : 50000,
        );
        expect(
          query[isStay ? 'max_price' : 'price_max'],
          mode == 'clear_apply'
              ? null
              : mode == 'invalid'
              ? 300000
              : 100000,
        );
        if (isStay) expect(query['guests'], 2);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final stay in [false, true]) {
    for (final backToOriginal in [false, true]) {
      testWidgets(
        'late header GPS cannot replace a newer destination: stay=$stay return=$backToOriginal',
        (tester) async {
          final pending = Completer<Position>();
          location.locate = () => pending.future;
          await open(
            tester,
            stay ? const LodgingListScreen() : const PropertyListScreen(),
          );
          final container = ProviderScope.containerOf(
            tester.element(find.byType(stay ? LodgingListScreen : PropertyListScreen)),
          );
          Future<void> destination(String name) => stay
              ? container.read(lodgingListProvider.notifier).load(search: name)
              : container
                    .read(propertyListProvider.notifier)
                    .updateFilters(PropertyQueryParams(search: name));
          await tester.runAsync(() => destination('Kampala'));
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Near me'));
          await tester.pump();
          await tester.runAsync(() async {
            await destination('Entebbe');
            if (backToOriginal) await destination('Kampala');
          });
          pending.complete(testPosition());
          await tester.pumpAndSettle();
          final query = requests
              .where((r) => r.path == (stay ? '/lodgings' : '/properties'))
              .last
              .queryParameters;
          expect(
            query[stay ? 'search' : 'q'],
            backToOriginal ? 'Kampala' : 'Entebbe',
          );
          expect(query[stay ? 'latitude' : 'lat'], isNull);
          expect(query[stay ? 'sort_by' : 'sort'], isNot('nearest'));
        },
      );
    }
    testWidgets(
      'header location loads once, clears text, uses nearest and preserves filters: stay=$stay',
      (tester) async {
        final pending = Completer<Position>();
        location.locate = () => pending.future;
        await open(
          tester,
          stay ? const LodgingListScreen() : const PropertyListScreen(),
        );
        final container = ProviderScope.containerOf(
          tester.element(find.byType(stay ? LodgingListScreen : PropertyListScreen)),
        );
        await tester.runAsync(() async {
          if (stay) {
            await container
                .read(lodgingListProvider.notifier)
                .load(
                  search: 'Old destination',
                  type: 'hotel',
                  minPrice: 50000,
                  guests: 3,
                  checkIn: DateTime(2027, 1, 10),
                  checkOut: DateTime(2027, 1, 13),
                );
          } else {
            await container
                .read(propertyListProvider.notifier)
                .updateFilters(
                  const PropertyQueryParams(
                    search: 'Old destination',
                    type: 'land',
                    category: 'rent',
                    priceMin: 50000,
                  ),
                );
          }
        });
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Near me'));
        await tester.pump();
        expect(
          tester
              .widget<IconButton>(
                find.byWidgetPredicate(
                  (widget) =>
                      widget is IconButton &&
                      widget.tooltip == 'Finding your location',
                ),
              )
              .onPressed,
          isNull,
        );
        // A budget adjustment made while GPS is pending must survive its result.
        await tester.runAsync(() async {
          if (stay) {
            await container
                .read(lodgingListProvider.notifier)
                .load(minPrice: 65000);
          } else {
            final params = container.read(propertyListProvider).params;
            await container
                .read(propertyListProvider.notifier)
                .updateFilters(params.copyWith(priceMin: 65000));
          }
        });
        pending.complete(testPosition());
        await tester.pumpAndSettle();
        final queries = requests
            .where((r) => r.path == (stay ? '/lodgings' : '/properties'))
            .last
            .queryParameters;
        expect(location.positionRequests, 1);
        expect(queries[stay ? 'latitude' : 'lat'], .3);
        expect(queries[stay ? 'longitude' : 'lng'], 32.5);
        expect(queries[stay ? 'radius' : 'radius_km'], 50);
        expect(queries[stay ? 'sort_by' : 'sort'], 'nearest');
        expect(queries[stay ? 'search' : 'q'], isNull);
        expect(queries[stay ? 'min_price' : 'price_min'], 65000);
        expect(queries['type'], stay ? 'hotel' : 'land');
        if (stay) {
          expect(queries['guests'], 3);
          expect(queries['check_in'], '2027-01-10');
          expect(queries['check_out'], '2027-01-13');
        } else {
          expect(queries['category'], 'rent');
        }
        await tester.tap(find.byTooltip('Clear location'));
        await tester.pumpAndSettle();
        final cleared = requests
            .where((r) => r.path == (stay ? '/lodgings' : '/properties'))
            .last
            .queryParameters;
        expect(cleared[stay ? 'latitude' : 'lat'], isNull);
        expect(cleared[stay ? 'radius' : 'radius_km'], isNull);
        expect(cleared[stay ? 'sort_by' : 'sort'], isNull);
        expect(cleared[stay ? 'min_price' : 'price_min'], 65000);
        expect(find.byTooltip('Near me'), findsOneWidget);
        expect(location.positionRequests, 1);
        expect(tester.takeException(), isNull);
      },
    );
    for (final failure in ['disabled', 'blocked', 'denied']) {
      testWidgets(
        'header location failure does not alter results: stay=$stay $failure',
        (tester) async {
          location.enabled = failure != 'disabled';
          location.permission = failure == 'blocked'
              ? LocationPermission.deniedForever
              : LocationPermission.denied;
          location.requestedPermission = LocationPermission.denied;
          await open(
            tester,
            stay ? const LodgingListScreen() : const PropertyListScreen(),
          );
          final before = requests.length;
          await tester.tap(find.byTooltip('Near me'));
          await tester.pumpAndSettle();
          expect(requests.length, before);
          expect(location.positionRequests, 0);
          expect(find.byType(SnackBar), findsOneWidget);
          if (failure == 'denied') {
            expect(find.text('Settings'), findsNothing);
          } else {
            await tester.tap(find.text('Settings'));
            await tester.pumpAndSettle();
            expect(
              failure == 'disabled'
                  ? location.locationSettings
                  : location.appSettings,
              1,
            );
          }
          location.enabled = true;
          location.permission = LocationPermission.whileInUse;
          await tester.tap(find.byTooltip('Near me'));
          await tester.pumpAndSettle();
          expect(find.byTooltip('Clear location'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final brightness in Brightness.values) {
    for (final scale in [1.0, 2.0]) {
      for (final width in [320.0, 600.0]) {
        testWidgets(
          'cards fit $width, text $scale, $brightness with honest facts',
          (tester) async {
            await open(
              tester,
              Scaffold(
                body: SingleChildScrollView(
                  child: Column(
                    children: [
                      PropertyCard(property: _property),
                      const SizedBox(height: 20),
                      LodgingCard(lodging: _lodging),
                    ],
                  ),
                ),
              ),
              width: width,
              scale: scale,
              brightness: brightness,
            );
            expect(tester.takeException(), isNull);
            expect(find.textContaining('beds'), findsNothing);
            expect(find.textContaining('baths'), findsNothing);
            expect(find.text('Verified owner'), findsOneWidget);
            expect(find.textContaining('/ month'), findsOneWidget);
            expect(find.text('Not yet reviewed'), findsOneWidget);
            expect(
              find.textContaining('Room selection may change the total'),
              findsOneWidget,
            );
            expect(find.textContaining('750,000'), findsOneWidget);
          },
        );
      }
    }
  }

  testWidgets('cards lead with price and mark facts with icons', (
    tester,
  ) async {
    await open(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: Column(
            children: [
              PropertyCard(
                property: _property.copyWith(
                  type: 'house',
                  metadata: {
                    'bedrooms': 1,
                    'bathrooms': 3,
                    'owner_identity_verified': true,
                  },
                ),
              ),
              LodgingCard(
                lodging: _lodging.copyWith(
                  averageRating: 4.7,
                  ratingsCount: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('1 bed'), findsOneWidget);
    expect(find.text('3 baths'), findsOneWidget);
    expect(find.textContaining('House · '), findsOneWidget);
    expect(find.byIcon(Icons.verified_rounded), findsOneWidget);
    expect(
      tester.getTopLeft(find.textContaining('/ month')).dy,
      lessThan(tester.getTopLeft(find.text('1 bed')).dy),
    );
    expect(find.text('Lodge · Entebbe, Uganda'), findsOneWidget);
    expect(find.text('4.7 · 12 reviews'), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
    expect(find.text('Wi-Fi'), findsOneWidget);
    expect(find.text('Parking'), findsOneWidget);
  });

  testWidgets(
    'bank-owned land cards preserve asking-price decimals and asset facts',
    (tester) async {
      await open(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: PropertyCard(
              property: _property.copyWith(
                type: 'bank_property',
                category: 'sale',
                currency: 'USD',
                price: 123456.75,
                metadata: {
                  'asset_type': 'land',
                  'bedrooms': 5,
                  'bathrooms': 2,
                  'tenure': 'mailo',
                },
              ),
            ),
          ),
        ),
      );
      expect(find.text('USD 123,456.75'), findsOneWidget);
      expect(find.textContaining('Bank-owned'), findsOneWidget);
      expect(find.textContaining('beds'), findsNothing);
      expect(find.textContaining('/ month'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final brightness in Brightness.values) {
    for (final stay in [false, true]) {
      testWidgets(
        'search draft applies once and preserves filters: stay=$stay $brightness',
        (tester) async {
          await open(
            tester,
            stay ? const LodgingListScreen() : const PropertyListScreen(),
            brightness: brightness,
            scale: 2,
          );
          final container = ProviderScope.containerOf(
            tester.element(find.byType(stay ? LodgingListScreen : PropertyListScreen)),
          );
          await tester.runAsync(() async {
            if (stay) {
              await container
                  .read(lodgingListProvider.notifier)
                  .load(
                    type: 'hotel',
                    minPrice: 50000,
                    latitude: 0.3,
                    longitude: 32.5,
                    radius: 50,
                  );
            } else {
              await container
                  .read(propertyListProvider.notifier)
                  .updateFilters(
                    const PropertyQueryParams(
                      type: 'bank_property',
                      category: 'sale',
                      priceMin: 50000,
                    ),
                  );
            }
          });
          await tester.pumpAndSettle();
          final before = requests
              .where((r) => r.path == (stay ? '/lodgings' : '/properties'))
              .length;
          await tester.tap(find.byType(MarketplaceSearchBar));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.widgetWithText(TextField, 'Destination'),
            'Entebbe',
          );
          if (stay) {
            await tester.ensureVisible(find.byTooltip('More guests'));
            await tester.tap(find.byTooltip('More guests'));
          } else {
            await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Rent'));
            await tester.tap(find.widgetWithText(ChoiceChip, 'Rent'));
          }
          expect(tester.takeException(), isNull);
          expect(
            requests
                .where((r) => r.path == (stay ? '/lodgings' : '/properties'))
                .length,
            before,
          );
          final search = find.widgetWithText(
            FilledButton,
            stay ? 'Search stays' : 'Search properties',
          );
          await tester.ensureVisible(search);
          await tester.tap(search);
          await tester.pumpAndSettle();
          final calls = requests
              .where((r) => r.path == (stay ? '/lodgings' : '/properties'))
              .toList();
          expect(calls.length, before + 1);
          final query = calls.last.queryParameters;
          expect(query[stay ? 'search' : 'q'], 'Entebbe');
          expect(query[stay ? 'min_price' : 'price_min'], 50000);
          if (stay) {
            expect(query['type'], 'hotel');
            expect(query['guests'], 2);
            expect(query['latitude'], isNull);
          } else {
            expect(query['category'], 'rent');
            expect(query['type'], isNull);
          }
          final prefs = await SharedPreferences.getInstance();
          expect(
            prefs.getStringList(
              'search_history_${stay ? 'stays' : 'properties'}',
            ),
            ['Entebbe'],
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'closing search discards its draft; clearing search preserves budget',
    (tester) async {
      await open(tester, const LodgingListScreen());
      final container = ProviderScope.containerOf(
        tester.element(find.byType(LodgingListScreen)),
      );
      await tester.runAsync(() async {
        await container
            .read(lodgingListProvider.notifier)
            .load(search: 'Kampala', minPrice: 90000, guests: 3);
      });
      await tester.pumpAndSettle();
      final before = requests.length;
      await tester.tap(find.byType(MarketplaceSearchBar));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Destination'),
        'Discard me',
      );
      await tester.tap(find.byTooltip('Close search'));
      await tester.pumpAndSettle();
      expect(requests.length, before);
      expect(container.read(lodgingListProvider).searchQuery, 'Kampala');
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      final state = container.read(lodgingListProvider);
      expect(state.searchQuery, isNull);
      expect(state.guests, 1);
      expect(state.minPrice, 90000);
      await tester.tap(find.byType(MarketplaceSearchBar));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Reset search and filters'));
      await tester.tap(find.text('Reset search and filters'));
      await tester.pumpAndSettle();
      expect(container.read(lodgingListProvider).minPrice, isNull);

      expect(tester.takeException(), isNull);
    },
  );

  for (final screen in [const PropertyListScreen(), const LodgingListScreen()]) {
    testWidgets(
      '${screen.runtimeType} header and filter sheet fit large text',
      (tester) async {
        dio.interceptors.clear();
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              final data = options.path == '/lodgings'
                  ? [_lodging.copyWith(latitude: 0.3, longitude: 32.5).toJson()]
                  : options.path == '/properties'
                  ? [_property.toJson()]
                  : [];
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    ..._page(),
                    'data': data,
                    'meta': <String, dynamic>{
                      ...(_page()['meta'] as Map),
                      'last_page': 1,
                    },
                  },
                ),
              );
            },
          ),
        );
        await open(tester, screen, scale: 2);
        expect(tester.takeException(), isNull);
        if (screen is PropertyListScreen) {
          final state = ProviderScope.containerOf(
            tester.element(find.byType(PropertyListScreen)),
          ).read(propertyListProvider);
          expect(state.error, isNull);
          expect(state.items.single.id, _property.id);
        }
        if (screen is LodgingListScreen) {
          final state = ProviderScope.containerOf(
            tester.element(find.byType(LodgingListScreen)),
          ).read(lodgingListProvider);
          expect(state.error, isNull);
          expect(state.items, isNotEmpty, reason: 'Loaded lodging results');
        }
        expect(find.byType(BrowseMapButton), findsOneWidget);
        await tester.tap(
          find.byTooltip(
            screen is PropertyListScreen ? 'Filter properties' : 'Filter lodgings',
          ),
        );
        await tester.pumpAndSettle();
      },
    );
  }

  testWidgets('failed save stays unsaved and a retry persists across widgets', (
    tester,
  ) async {
    auth = _Auth(_user);
    var fail = true;
    dio.interceptors.clear();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          if (fail) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.connectionError,
              ),
            );
          } else {
            handler.resolve(
              Response(requestOptions: options, statusCode: 201, data: {}),
            );
          }
        },
      ),
    );
    await open(
      tester,
      const Scaffold(
        body: Row(
          children: [
            SavedListingButton(kind: 'lodgings', id: 'stay-1'),
            SavedListingButton(kind: 'lodgings', id: 'stay-1'),
          ],
        ),
      ),
    );
    await tester.tap(find.byTooltip('Save listing').first);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Save listing'), findsNWidgets(2));
    expect(find.textContaining('Could not update'), findsOneWidget);
    fail = false;
    await tester.tap(find.byTooltip('Save listing').first);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Remove saved listing'), findsNWidgets(2));
    expect(requests.last.path, '/favorites/lodgings/stay-1');
    expect(requests.last.method, 'POST');
    auth.signOutForTest();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Save listing'), findsNWidgets(2));
  });

  testWidgets('guests sign in before a save request', (tester) async {
    await open(
      tester,
      const Scaffold(
        body: SavedListingButton(kind: 'lodgings', id: 'stay-1'),
      ),
    );
    await tester.tap(find.byTooltip('Save listing'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(requests.where((request) => request.method == 'POST'), isEmpty);
  });

  testWidgets('saved listings switch kind and disappear after removal', (
    tester,
  ) async {
    auth = _Auth(_user);
    dio.interceptors.clear();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {
                ..._page(),
                'data':
                    options.method == 'GET' &&
                        options.path == '/favorites/lodgings'
                    ? [_lodging.copyWith(isFavorited: true).toJson()]
                    : [],
              },
            ),
          );
        },
      ),
    );
    await open(tester, const SavedListingsScreen(), scale: 2);
    await tester.ensureVisible(find.text('Lodgings'));
    await tester.tap(find.text('Lodgings'));
    await tester.pumpAndSettle();
    expect(find.text(_lodging.title), findsOneWidget);
    await tester.tap(find.byTooltip('Remove saved listing'));
    await tester.pumpAndSettle();
    expect(find.text(_lodging.title), findsNothing);
    expect(requests.last.method, 'DELETE');
    expect(find.textContaining('Nothing saved here yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test(
    'lodging refresh and pagination preserve dates, guests and price filters',
    () async {
      final container = ProviderContainer(
        overrides: [dioClientProvider.overrideWithValue(client)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(lodgingListProvider.notifier);
      await notifier.load(
        checkIn: DateTime(2027, 1, 10),
        checkOut: DateTime(2027, 1, 13),
        guests: 3,
        type: 'hotel',
        minPrice: 50000,
        maxPrice: 300000,
      );
      await notifier.refresh();
      await notifier.loadMore();
      expect(requests.length, 3);
      for (final request in requests) {
        expect(request.queryParameters, containsPair('check_in', '2027-01-10'));
        expect(
          request.queryParameters,
          containsPair('check_out', '2027-01-13'),
        );
        expect(request.queryParameters, containsPair('guests', 3));
        expect(request.queryParameters, containsPair('min_price', 50000));
        expect(request.queryParameters, containsPair('type', 'hotel'));
      }
      expect(requests.last.queryParameters['page'], 2);
    },
  );

  test(
    'map viewport search retains stay filters and clears coordinate-only nearest sorting',
    () async {
      final container = ProviderContainer(
        overrides: [dioClientProvider.overrideWithValue(client)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(lodgingListProvider.notifier);
      await notifier.load(
        latitude: .3,
        longitude: 32.5,
        radius: 50,
        sortBy: 'nearest',
        minPrice: 50000,
        type: 'hotel',
        guests: 3,
        checkIn: DateTime(2027, 1, 10),
        checkOut: DateTime(2027, 1, 13),
      );
      notifier.updateBoundsFilter(.4, .2, 32.6, 32.4);
      await notifier.refresh();
      final query = requests.last.queryParameters;
      expect(query['latitude'], isNull);
      expect(query['sort_by'], isNull);
      expect(query['north'], .4);
      expect(query['south'], .2);
      expect(query['east'], 32.6);
      expect(query['west'], 32.4);
      expect(query['min_price'], 50000);
      expect(query['guests'], 3);
      expect(query['check_in'], '2027-01-10');
      expect(query['check_out'], '2027-01-13');
    },
  );

  test('a slow old lodging request cannot overwrite a newer filter', () async {
    final pending = <RequestInterceptorHandler>[];
    dio.interceptors.clear();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          pending.add(handler);
        },
      ),
    );
    final container = ProviderContainer(
      overrides: [dioClientProvider.overrideWithValue(client)],
    );
    addTearDown(container.dispose);
    final notifier = container.read(lodgingListProvider.notifier);
    final old = notifier.load(type: 'hotel');
    while (pending.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    final fresh = notifier.load(type: 'villa');
    while (pending.length < 2) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    pending[1].resolve(
      Response(
        requestOptions: requests[1],
        statusCode: 200,
        data: {
          ..._page(),
          'data': [const Lodging(id: 'new', title: 'Villa').toJson()],
        },
      ),
    );
    await fresh;
    pending[0].resolve(
      Response(
        requestOptions: requests[0],
        statusCode: 200,
        data: {
          ..._page(),
          'data': [const Lodging(id: 'old', title: 'Hotel').toJson()],
        },
      ),
    );
    await old;
    expect(container.read(lodgingListProvider).items.single.id, 'new');
    expect(container.read(lodgingListProvider).typeFilter, 'villa');
  });
}
