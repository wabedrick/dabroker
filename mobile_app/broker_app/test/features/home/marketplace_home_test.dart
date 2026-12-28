import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/theme/app_theme.dart';
import 'package:broker_app/data/models/booking.dart';
import 'package:broker_app/data/models/booking_payment.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/bookings/providers/booking_list_provider.dart';
import 'package:broker_app/features/bookings/providers/booking_provider.dart';
import 'package:broker_app/features/home/providers/home_providers.dart';
import 'package:broker_app/features/home/screens/marketplace_home_screen.dart';
import 'package:broker_app/features/lodgings/providers/lodging_list_provider.dart';
import 'package:broker_app/features/lodgings/screens/lodging_list_screen.dart';
import 'package:broker_app/features/properties/providers/property_list_provider.dart';
import 'package:broker_app/features/properties/screens/property_list_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/routed_app.dart';

class _Client implements DioClient {
  @override
  final dio = Dio(BaseOptions(baseUrl: 'https://example.invalid'));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Bookings extends StateNotifier<BookingListState>
    implements BookingListNotifier {
  _Bookings(super.state);
  @override
  Future<void> refresh() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Property _property(String id, String title) => Property(
  id: id,
  title: title,
  type: 'house',
  category: 'sale',
  price: 450000000,
  currency: 'UGX',
  city: 'Kampala',
);

const _stay = Lodging(
  id: 'stay-1',
  title: 'Lakeside lodge',
  city: 'Entebbe',
  pricePerNight: 250000,
  currency: 'UGX',
  averageRating: 4.7,
  ratingsCount: 12,
);

void main() {
  late List<RequestOptions> requests;
  late Map<String, Object> answers;
  late Set<String> failing;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    failing = {};
    answers = {
      '/properties/promoted': [
        _property('featured', 'Hilltop mansion').toJson(),
      ],
      '/properties': [_property('latest', 'Garden bungalow').toJson()],
      '/lodgings': [_stay.toJson()],
      '/auctions': [
        {
          'id': 1,
          'public_id': 'auction-1',
          'property_id': 1,
          'seller_id': 2,
          'start_time': DateTime.now()
              .subtract(const Duration(days: 1))
              .toIso8601String(),
          'end_time': DateTime.now()
              .add(const Duration(days: 2, minutes: 5))
              .toIso8601String(),
          'starting_price': 1000000,
          'currency': 'UGX',
          'status': 'active',
          'property': _property('sold', 'Auctioned cottage').toJson(),
        },
      ],
    };
  });

  Future<ProviderContainer> open(
    WidgetTester tester, {
    double width = 400,
    double scale = 1,
    Brightness brightness = Brightness.light,
    BookingListState bookings = const BookingListState(loading: false),
  }) async {
    requests = [];
    final client = _Client();
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          if (failing.contains(options.path)) {
            handler.reject(
              DioException.connectionError(
                requestOptions: options,
                reason: 'offline',
              ),
            );
            return;
          }
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {
                'data': answers[options.path] ?? <Object>[],
                'links': <String, dynamic>{},
                'meta': {
                  'current_page': 1,
                  'last_page': 1,
                  'per_page': 15,
                  'total': 1,
                },
              },
            ),
          );
        },
      ),
    );
    // Tall enough to build every section.
    tester.view.physicalSize = Size(width, 5200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioClientProvider.overrideWithValue(client),
          signedInAccount(roles: const ['buyer']),
          bookingListsProvider.overrideWith((ref, host) => _Bookings(bookings)),
          startRouterAtPath('/'),
        ],
        child: RoutedTestApp(
          theme: brightness == Brightness.dark
              ? AppTheme.darkTheme
              : AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: true,
            ),
            child: child!,
          ),
        ),
      ),
    );
    // Bundled fonts load asynchronously; let them finish before asserting.
    GoogleFonts.config.allowRuntimeFetching = false;
    await tester.runAsync(GoogleFonts.pendingFonts);
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(
      tester.element(find.byType(MarketplaceHomeScreen)),
    );
  }

  Booking booking(DateTime checkIn, {BookingPayment? payment}) => Booking(
    id: 1,
    publicId: 'trip-1',
    userId: 1,
    lodgingId: 1,
    checkIn: checkIn,
    checkOut: checkIn.add(const Duration(days: 2)),
    checkInTime: '15:00',
    guestsCount: 1,
    totalPrice: 250000,
    status: 'confirmed',
    payment: payment,
    lodging: _stay,
  );

  for (final brightness in Brightness.values) {
    for (final (width, scale) in [(320.0, 2.0), (400.0, 1.0), (800.0, 1.0)]) {
      testWidgets('Home fits $width, text $scale, $brightness', (tester) async {
        await open(
          tester,
          width: width,
          scale: scale,
          brightness: brightness,
          bookings: BookingListState(
            loading: false,
            items: [booking(DateTime.now().add(const Duration(days: 1)))],
          ),
        );
        expect(tester.takeException(), isNull);
        // The clock and battery icons contrast with the page behind them.
        expect(
          SystemChrome.latestStyle?.statusBarIconBrightness,
          brightness == Brightness.dark ? Brightness.light : Brightness.dark,
        );
        expect(find.text('Hilltop mansion'), findsOneWidget);
        // A paid placement always says so.
        expect(find.text('Sponsored'), findsOneWidget);
        expect(find.text('Top-rated stays'), findsOneWidget);
        expect(find.text('4.7 · 12 reviews'), findsOneWidget);
        expect(find.text('Auctioned cottage'), findsOneWidget);
        expect(find.textContaining('Ends in 2d'), findsOneWidget);
        expect(find.text('Garden bungalow'), findsOneWidget);
        expect(find.text('You check in tomorrow'), findsOneWidget);
        expect(find.text('Lakeside lodge · from 15:00'), findsOneWidget);
      });
    }
  }

  testWidgets('empty sections disappear and unrated stays are not top-rated', (
    tester,
  ) async {
    answers['/properties/promoted'] = <Object>[];
    answers['/auctions'] = <Object>[];
    answers['/lodgings'] = [_stay.copyWith(ratingsCount: 0).toJson()];
    await open(tester);
    expect(find.text('Featured properties'), findsNothing);
    expect(find.text('Live auctions'), findsNothing);
    expect(find.text('Top-rated stays'), findsNothing);
    expect(find.text('Places to stay'), findsOneWidget);
    expect(find.text('You check in tomorrow'), findsNothing);
  });

  testWidgets('one failed section leaves the others and can be retried', (
    tester,
  ) async {
    failing = {'/lodgings'};
    await open(tester);
    expect(find.text('Garden bungalow'), findsOneWidget);
    expect(find.text('Could not load this part.'), findsOneWidget);
    failing = {};
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Lakeside lodge'), findsOneWidget);
    expect(find.text('Could not load this part.'), findsNothing);
  });

  testWidgets('with nothing reachable Home shows one message, not four', (
    tester,
  ) async {
    failing = {'/lodgings', '/auctions', '/properties', '/properties/promoted'};
    await open(tester);
    expect(find.text('Could not load this part.'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
    failing = {};
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Garden bungalow'), findsOneWidget);
  });

  testWidgets('an open payment is the next step', (tester) async {
    await open(
      tester,
      bookings: BookingListState(
        loading: false,
        items: [
          booking(
            DateTime.now().add(const Duration(days: 30)),
            payment: BookingPayment(
              status: 'unpaid',
              canPay: true,
              dueAt: DateTime.now().add(const Duration(hours: 5)),
            ),
          ),
        ],
      ),
    );
    expect(find.text('Pay to keep your booking'), findsOneWidget);
    expect(find.textContaining('Lakeside lodge · pay by'), findsOneWidget);
  });

  testWidgets('trips saved on the phone never appear on Home', (tester) async {
    final container = await open(
      tester,
      bookings: BookingListState(
        loading: false,
        savedAt: DateTime.now(),
        items: [booking(DateTime.now())],
      ),
    );
    expect(container.read(homeNextStepProvider), isNull);
    expect(find.text('You check in today'), findsNothing);
  });

  testWidgets('searching to buy opens Explore on properties for sale', (
    tester,
  ) async {
    final container = await open(tester);
    await tester.tap(find.text('Buy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Where are you looking?'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Ntinda');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.byType(PropertyListScreen), findsOneWidget);
    final params = container.read(propertyListProvider).params;
    expect(params.category, 'sale');
    expect(params.search, 'Ntinda');
    expect(requests.last.queryParameters['q'], 'Ntinda');
    expect(find.text('Ntinda'), findsOneWidget);
  });

  testWidgets('searching to stay opens Explore on lodgings', (tester) async {
    final container = await open(tester);
    await tester.tap(find.text('Stay'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Where would you like to stay?'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Entebbe');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.byType(LodgingListScreen), findsOneWidget);
    expect(container.read(lodgingListProvider).searchQuery, 'Entebbe');
  });
}
