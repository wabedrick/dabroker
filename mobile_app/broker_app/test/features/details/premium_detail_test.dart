import 'dart:async';
import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_features_provider.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/widgets/listing_detail_gallery.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/data/models/property_price_history.dart';
import 'package:broker_app/features/properties/widgets/property_detail_widgets.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/lodging_room.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/properties/screens/property_detail_screen.dart';
import 'package:broker_app/features/lodgings/screens/lodging_detail_screen.dart';
import 'package:broker_app/features/lodgings/widgets/lodging_detail_sections.dart';
import 'package:broker_app/features/lodgings/widgets/lodging_reservation_bar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:intl/intl.dart';

class _Client extends Mock implements DioClient {}

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth(User? user)
    : super(AuthState(user: user, isAuthenticated: user != null));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _buyer = User(
  id: 1,
  name: 'Test Buyer',
  preferredRole: 'buyer',
  status: 'active',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);
const _room = LodgingRoom(
  id: 'room-1',
  name: 'Garden suite with a private terrace and a peaceful view',
  price: 125000.50,
  currency: 'UGX',
  capacity: 3,
  quantity: 4,
  description: 'A spacious room with natural light.',
  features: ['wifi', 'private bathroom'],
);
const _lodging = Lodging(
  id: 'stay-1',
  title: 'A peaceful lakeside lodge in Entebbe with beautiful gardens',
  pricePerNight: 150000,
  currency: 'UGX',
  type: 'lodge',
  city: 'Entebbe',
  country: 'Uganda',
  maxGuests: 3,
  totalRooms: 5,
  hostId: 2,
  isAvailable: true,
  description: 'Enjoy a peaceful stay in our gardens.',
  amenities: ['wifi', 'parking'],
  rules: ['No smoking indoors'],
  rooms: [_room],
  host: LodgingHost(id: 2, name: 'Garden Lodge host'),
);
const _property = Property(
  id: 'property-1',
  title: 'Bank-owned land with road access in a quiet Kampala neighbourhood',
  type: 'bank_property',
  category: 'sale',
  price: 120000000.50,
  currency: 'UGX',
  size: 1.5,
  sizeUnit: 'acres',
  city: 'Kampala',
  status: 'approved',
  owner: PropertyUserSummary(
    id: 2,
    name: 'Property owner',
    preferredRole: 'seller',
  ),
  description: 'A spacious parcel ready for your plans.',
  metadata: {
    'asset_type': 'land',
    'bedrooms': 3,
    'bathrooms': 2,
    'tenure': 'mailo',
    'owner_identity_verified': true,
    'promotion_label': null,
  },
  amenities: ['Road Access', 'Self-Contained'],
);

void main() {
  late Dio dio;
  late _Client client;
  late List<RequestOptions> requests;
  setUp(() {
    dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'));
    client = _Client();
    when(() => client.dio).thenReturn(dio);
    requests = [];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: <String, dynamic>{
                'available_rooms': 5,
                'data': options.path == '/bookings' && options.method == 'POST'
                    ? <String, dynamic>{
                        'id': 1,
                        'public_id': 'booking-1',
                        'user_id': 1,
                        'lodging_id': 1,
                        'check_in': (options.data as Map)['check_in'],
                        'check_out': (options.data as Map)['check_out'],
                        'guests_count': 1,
                        'rooms_count': 2,
                        'total_price': 600000,
                        'status': 'pending',
                      }
                    : options.path.startsWith('/properties/')
                    ? _property.toJson()
                    : options.path.startsWith('/lodgings/')
                    ? _lodging.toJson()
                    : <dynamic>[],
              },
            ),
          );
        },
      ),
    );
  });
  Future<void> open(
    WidgetTester tester,
    Widget child, {
    User? user,
    double width = 320,
    double height = 900,
    double scale = 1,
    Brightness brightness = Brightness.light,
    bool settle = true,
    bool plans = true,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioClientProvider.overrideWithValue(client),
          appFeaturesProvider.overrideWith(
            (ref) => AppFeatures(digitalPurchases: plans),
          ),
          authStateProvider.overrideWith((ref) => _Auth(user)),
        ],
        child: MaterialApp(
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.teal,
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
    if (settle) await tester.pumpAndSettle();
  }

  testWidgets('cached property remains usable while details refresh', (
    tester,
  ) async {
    final pending = Completer<void>();
    dio.interceptors.insert(
      0,
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (options.path == '/properties/property-1') await pending.future;
          handler.next(options);
        },
      ),
    );
    await open(
      tester,
      const PropertyDetailScreen(
        propertyId: 'property-1',
        initialProperty: _property,
      ),
      settle: false,
    );
    expect(find.text(_property.title).hitTestable(), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -400),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    pending.complete();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('lodging refresh ignores older responses and survives disposal', (
    tester,
  ) async {
    final pending = <RequestInterceptorHandler>[];
    final options = <RequestOptions>[];
    dio.interceptors.insert(
      0,
      InterceptorsWrapper(
        onRequest: (request, handler) {
          if (request.path == '/lodgings/stay-1') {
            options.add(request);
            pending.add(handler);
          } else {
            handler.next(request);
          }
        },
      ),
    );
    await open(
      tester,
      const LodgingDetailScreen(lodgingId: 'stay-1', initialLodging: _lodging),
      settle: false,
    );
    expect(find.text(_lodging.title).hitTestable(), findsOneWidget);
    final refresh = tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh;
    final latest = refresh();
    for (var i = 0; i < 30 && pending.length < 2; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(pending, hasLength(2));
    pending[1].resolve(
      Response(
        requestOptions: options[1],
        statusCode: 200,
        data: {'data': _lodging.copyWith(title: 'Latest stay').toJson()},
      ),
    );
    await tester.pumpAndSettle();
    await latest;
    pending[0].resolve(
      Response(
        requestOptions: options[0],
        statusCode: 200,
        data: {'data': _lodging.toJson()},
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Latest stay'), findsOneWidget);
    final disposedRequest = refresh();
    for (var i = 0; i < 30 && pending.length < 3; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(pending, hasLength(3));
    await tester.pumpWidget(const SizedBox());
    pending[2].resolve(
      Response(
        requestOptions: options[2],
        statusCode: 200,
        data: {'data': _lodging.toJson()},
      ),
    );
    await tester.pumpAndSettle();
    await disposedRequest;
    expect(tester.takeException(), isNull);
  });

  testWidgets('long lodging room inventory builds only nearby cards', (
    tester,
  ) async {
    final rooms = List.generate(
      100,
      (i) => _room.copyWith(id: 'room-$i', name: 'Room $i'),
    );
    final stay = _lodging.copyWith(rooms: rooms);
    dio.interceptors.insert(
      0,
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.path == '/lodgings/stay-1') {
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {'data': stay.toJson()},
              ),
            );
          } else {
            handler.next(options);
          }
        },
      ),
    );
    await open(
      tester,
      LodgingDetailScreen(lodgingId: stay.id, initialLodging: stay),
    );
    expect(find.byType(LodgingRoomCard).evaluate().length, lessThan(5));
    final scrollable = find
        .descendant(
          of: find.byType(CustomScrollView),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Room 20'),
      500,
      scrollable: scrollable,
      maxScrolls: 60,
    );
    expect(find.text('Room 20'), findsOneWidget);
    expect(find.byType(LodgingRoomCard).evaluate().length, lessThan(8));
    expect(find.text('Room 99'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'property details fit $brightness at text scale $scale and filter land facts',
        (tester) async {
          await open(
            tester,
            const PropertyDetailScreen(
              propertyId: 'property-1',
              initialProperty: _property,
            ),
            brightness: brightness,
            scale: scale,
          );
          expect(tester.takeException(), isNull);
          expect(find.text(_property.title), findsOneWidget);
          expect(find.textContaining('Beds'), findsNothing);
          expect(find.textContaining('Baths'), findsNothing);
          expect(find.text('Owner Identity Verified'), findsNothing);
          expect(find.text('Self-contained'), findsNothing);
          expect(find.text('Verified owner'), findsOneWidget);
          expect(find.text('UGX 120,000,000.50'), findsOneWidget);
          expect(find.byIcon(Icons.favorite_border), findsOneWidget);
          await tester.drag(
            find.byType(SingleChildScrollView).first,
            const Offset(0, -1800),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
      testWidgets(
        'lodging details fit $brightness at text scale $scale with real room and review facts',
        (tester) async {
          await open(
            tester,
            const LodgingDetailScreen(
              lodgingId: 'stay-1',
              initialLodging: _lodging,
            ),
            brightness: brightness,
            scale: scale,
          );
          expect(find.text(_lodging.title), findsOneWidget);
          expect(find.text('Not yet reviewed'), findsOneWidget);
          expect(find.text('Reserve'), findsOneWidget);
          expect(find.textContaining('/ night'), findsOneWidget);
          await tester.scrollUntilVisible(
            find.text('Book this room'),
            250,
            scrollable: find
                .descendant(
                  of: find.byType(CustomScrollView),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          for (var i = 0; i < 5; i++) {
            await tester.drag(
              find.byType(CustomScrollView).first,
              const Offset(0, -650),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
          expect(find.text('House rules'), findsOneWidget);
          expect(
            find.text('No reviews yet. Share your experience after your stay.'),
            findsOneWidget,
          );
        },
      );
    }
  }

  testWidgets('gallery counts swipe pages and opens a zoomable viewer', (
    tester,
  ) async {
    await open(
      tester,
      const Scaffold(
        body: ListingDetailGallery(images: ['', '', ''], heroTag: 'gallery'),
      ),
    );
    expect(find.text('1 / 3 photos'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(-320, 0));
    await tester.pumpAndSettle();
    expect(find.text('2 / 3 photos'), findsOneWidget);
    await tester.tap(find.text('2 / 3 photos'));
    await tester.pumpAndSettle();
    expect(find.text('Photo 2 of 3'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsWidgets);
    await tester.drag(find.byType(PageView).last, const Offset(-320, 0));
    await tester.pumpAndSettle();
    expect(find.text('Photo 3 of 3'), findsOneWidget);
    await tester.tap(find.byTooltip('Close photos'));
    await tester.pumpAndSettle();
    expect(find.text('3 / 3 photos'), findsOneWidget);
  });

  testWidgets(
    'reservation bar fits a short screen and disables unavailable bookings',
    (tester) async {
      var reserved = 0;
      await open(
        tester,
        Scaffold(
          bottomNavigationBar: LodgingReservationBar(
            price: 'UGX 999,999,999.50 / night',
            onReserve: () => reserved++,
          ),
        ),
        scale: 2,
        height: 320,
      );
      await tester.ensureVisible(find.text('Reserve'));
      await tester.tap(find.text('Reserve'));
      expect(reserved, 1);
      expect(tester.takeException(), isNull);
      await open(
        tester,
        Scaffold(
          bottomNavigationBar: LodgingReservationBar(
            price: 'Price on request',
            available: false,
            onReserve: () => reserved++,
          ),
        ),
        scale: 2,
      );
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
    },
  );

  testWidgets(
    'estimate uses room currency, nights and room count without an invented surcharge',
    (tester) async {
      await open(
        tester,
        const Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: LodgingBookingEstimate(
                rate: 123.50,
                currency: 'USD',
                nights: 3,
                rooms: 2,
              ),
            ),
          ),
        ),
        scale: 2,
      );
      expect(find.text('USD 741'), findsOneWidget);
      expect(find.text('3 nights · 2 rooms'), findsOneWidget);
      expect(find.textContaining('10%'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'price history and comparisons fit large text and keep their actions',
    (tester) async {
      var compared = false;
      await open(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const PriceHistorySection(
                    currency: 'UGX',
                    history: [
                      PropertyPriceHistory(
                        oldPrice: 200000000,
                        newPrice: 150000000,
                      ),
                    ],
                  ),
                  SimilarPropertiesSection(
                    properties: [_property],
                    onTap: (_) {},
                    onCompare: (_) => compared = true,
                  ),
                ],
              ),
            ),
          ),
        ),
        scale: 2,
      );
      expect(find.text('−UGX 50,000,000'), findsNWidgets(2));
      await tester.ensureVisible(find.text('Compare properties'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Compare properties'));
      expect(compared, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('visitors can report a listing, its photos and its lister', (
    tester,
  ) async {
    for (final (screen, menu) in const [
      (
        PropertyDetailScreen(
          propertyId: 'property-1',
          initialProperty: _property,
        ),
        'Property options',
      ),
      (
        LodgingDetailScreen(lodgingId: 'stay-1', initialLodging: _lodging),
        'Lodging options',
      ),
    ]) {
      await open(tester, screen, user: _buyer);
      await tester.tap(find.byTooltip(menu));
      await tester.pumpAndSettle();
      expect(find.textContaining('Block '), findsOneWidget);
      expect(find.textContaining('Report '), findsNWidgets(2));
      await tester.tap(find.textContaining('Report ').first);
      await tester.pumpAndSettle();
      expect(find.text('Fraud or scam'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Cancel'));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('the photo viewer reports the photo on show', (tester) async {
    final reported = <int>[];
    await open(
      tester,
      Scaffold(
        body: ListingDetailGallery(
          images: const ['', '', ''],
          heroTag: 'gallery',
          onReport: (_, index) => reported.add(index),
        ),
      ),
    );
    await tester.tap(find.text('1 / 3 photos'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(PageView).last, const Offset(-320, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Report this photo'));
    expect(reported, [1]);
  });

  testWidgets('an owner is not offered a boost while promotions are off', (
    tester,
  ) async {
    await open(
      tester,
      const PropertyDetailScreen(
        propertyId: 'property-1',
        initialProperty: _property,
      ),
      user: _buyer.copyWith(id: 2, preferredRole: 'seller'),
      plans: false,
    );
    await tester.tap(find.byTooltip('Manage property'));
    await tester.pumpAndSettle();
    expect(find.text('Edit property'), findsOneWidget);
    expect(find.text('Included property boost'), findsNothing);
  });

  testWidgets(
    'owner management menus keep editing, availability, boosts and delete confirmation',
    (tester) async {
      final owner = _buyer.copyWith(id: 2, preferredRole: 'seller');
      await open(
        tester,
        const PropertyDetailScreen(
          propertyId: 'property-1',
          initialProperty: _property,
        ),
        user: owner,
      );
      await tester.tap(find.byTooltip('Manage property'));
      await tester.pumpAndSettle();
      expect(find.text('Included property boost'), findsOneWidget);
      expect(find.text('Edit property'), findsOneWidget);
      expect(find.text('Mark unavailable'), findsOneWidget);
      await tester.tap(find.text('Delete property'));
      await tester.pumpAndSettle();
      expect(find.text('Cancel'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(requests.where((request) => request.method == 'DELETE'), isEmpty);
      await open(
        tester,
        const LodgingDetailScreen(
          lodgingId: 'stay-1',
          initialLodging: _lodging,
        ),
        user: owner,
      );
      expect(find.text('Reserve'), findsNothing);
      // Hosts have no reservation bar, so the page itself shows the price.
      expect(find.textContaining('/ night'), findsOneWidget);
      await tester.tap(find.byTooltip('Manage lodging'));
      await tester.pumpAndSettle();
      expect(find.text('Manage rooms'), findsOneWidget);
      expect(find.text('Edit lodging'), findsOneWidget);
      expect(find.text('Delete lodging'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'reservation opens the existing booking flow with usable counters',
    (tester) async {
      await open(
        tester,
        const LodgingDetailScreen(
          lodgingId: 'stay-1',
          initialLodging: _lodging,
        ),
        user: _buyer,
        scale: 2,
      );
      await tester.ensureVisible(find.text('Reserve'));
      await tester.tap(find.text('Reserve'));
      await tester.pumpAndSettle();
      expect(find.text('Book ${_lodging.title}'), findsOneWidget);
      final sheetScroll = find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.byTooltip('More rooms'),
        220,
        scrollable: sheetScroll,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More rooms'));
      await tester.pumpAndSettle();
      expect(find.text('2'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Book Now'),
        220,
        scrollable: sheetScroll,
      );
      expect(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
        isNotNull,
      );
      await tester.scrollUntilVisible(
        find.text('Dates'),
        -220,
        scrollable: sheetScroll,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dates'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Switch to input'));
      await tester.pumpAndSettle();
      final dateFields = find.descendant(
        of: find.byType(DateRangePickerDialog),
        matching: find.byType(TextField),
      );
      final start = DateTime.now().add(const Duration(days: 1));
      final end = start.add(const Duration(days: 2));
      await tester.enterText(
        dateFields.at(0),
        DateFormat.yMd('en_US').format(start),
      );
      await tester.enterText(
        dateFields.at(1),
        DateFormat.yMd('en_US').format(end),
      );
      await tester.tap(find.text('Use dates'));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Book Now'),
        250,
        scrollable: find
            .descendant(
              of: find.byType(BottomSheet),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.text('UGX 600,000'), findsOneWidget);
      await tester.tap(find.text('Book Now'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pumpAndSettle();
      final booking = requests.singleWhere(
        (request) => request.path == '/bookings' && request.method == 'POST',
      );
      expect((booking.data as Map)['rooms_count'], 2);
      expect((booking.data as Map)['guests_count'], 1);
      expect(tester.takeException(), isNull);
    },
  );
}
