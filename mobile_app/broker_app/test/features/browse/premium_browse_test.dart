import 'dart:async';

import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/widgets/browse_controls.dart';
import 'package:broker_app/core/widgets/saved_listing_button.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/lodgings/providers/lodging_list_provider.dart';
import 'package:broker_app/features/lodgings/screens/lodging_list_screen.dart';
import 'package:broker_app/features/lodgings/widgets/lodging_card.dart';
import 'package:broker_app/features/properties/screens/home_screen.dart';
import 'package:broker_app/features/properties/providers/property_list_provider.dart';
import 'package:broker_app/features/profile/screens/saved_listings_screen.dart';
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
  setUp(() {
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

  for (final screen in [const HomeScreen(), const LodgingListScreen()]) {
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
        if (screen is HomeScreen) {
          final state = ProviderScope.containerOf(
            tester.element(find.byType(HomeScreen)),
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
            screen is HomeScreen ? 'Filter properties' : 'Filter lodgings',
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
    while (pending.length < 1) {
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
