import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/auth/screens/login_screen.dart';
import 'package:broker_app/features/auctions/models/auction.dart';
import 'package:broker_app/features/auctions/screens/auction_list_screen.dart';
import 'package:broker_app/features/auctions/screens/auction_detail_screen.dart';
import 'package:broker_app/features/auctions/screens/create_auction_screen.dart';
import 'package:broker_app/features/marketplace/screens/marketplace_verification_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/routed_app.dart';
import 'package:dio/dio.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Client extends Mock implements DioClient {}

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth(User? user)
    : super(AuthState(user: user, isAuthenticated: user != null));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _buyer = User(
  id: 1,
  name: 'Test buyer',
  preferredRole: 'buyer',
  status: 'active',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);
const _property = Property(
  id: 'property-1',
  title: 'Land with road access in a quiet Kampala neighbourhood',
  city: 'Kampala',
  type: 'land',
  category: 'sale',
  price: 100000,
  currency: 'UGX',
);
Map<String, dynamic> auctionJson({
  String id = 'auction-1',
  String status = 'active',
  int count = 12,
}) => {
  'id': 1,
  'public_id': id,
  'seller_id': 99,
  'status': status,
  'currency': 'UGX',
  'bid_count': count,
  'server_time': DateTime.now().toUtc().toIso8601String(),
  'start_time': DateTime.now()
      .add(Duration(hours: status == 'scheduled' ? 1 : -1))
      .toUtc()
      .toIso8601String(),
  'end_time': DateTime.now()
      .add(Duration(hours: status == 'completed' ? -1 : 3))
      .toUtc()
      .toIso8601String(),
  'starting_price': '90000.00',
  'current_price': '100000.00',
  'minimum_next_bid': '101000.00',
  'bid_increment': '1000.00',
  'property': _property.toJson(),
};
Map<String, dynamic> emptyPage() => {
  'data': <dynamic>[],
  'meta': <String, dynamic>{
    'current_page': 1,
    'last_page': 1,
    'per_page': 15,
    'total': 0,
  },
  'links': <String, dynamic>{},
};

void main() {
  late Dio dio;
  late _Client client;
  late List<RequestOptions> requests;
  var rejectBid = false;
  bool? identityVerified;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'));
    client = _Client();
    when(() => client.dio).thenReturn(dio);
    requests = [];
    rejectBid = false;
    identityVerified = null;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          if (options.path.endsWith('/bid')) {
            if (rejectBid) {
              final response = Response(
                requestOptions: options,
                statusCode: 422,
                data: {
                  'message': 'Another bid was accepted.',
                  'minimum_next_bid': '102000.00',
                },
              );
              handler.reject(
                DioException(
                  requestOptions: options,
                  type: DioExceptionType.badResponse,
                  response: response,
                ),
              );
            } else {
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 201,
                  data: <String, dynamic>{
                    'id': 1,
                    'public_id': 'bid-1',
                    'amount': (options.data as Map)['amount'],
                    'created_at': DateTime.now().toIso8601String(),
                  },
                ),
              );
            }
            return;
          }
          dynamic payload = emptyPage();
          if (options.path == '/auctions') {
            if (options.method == 'POST') {
              payload = auctionJson(status: 'scheduled', count: 0);
            } else {
              final filter = options.queryParameters['status'];
              final page = options.queryParameters['page'] as int? ?? 1;
              payload = <String, dynamic>{
                'data': [
                  auctionJson(
                    id: 'auction-$page',
                    status: filter == 'upcoming'
                        ? 'scheduled'
                        : filter == 'ended'
                        ? 'completed'
                        : 'active',
                  ),
                ],
                'current_page': page,
                'last_page': 2,
              };
            }
          } else if (options.path.startsWith('/auctions/')) {
            payload = {
              ...auctionJson(),
              'viewer_identity_verified': ?identityVerified,
            };
          }
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: options.method == 'POST' ? 201 : 200,
              data: payload,
            ),
          );
        },
      ),
    );
  });
  Future<void> open(
    WidgetTester tester,
    Widget child, {
    String? location,
    User? user,
    double scale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          location == null ? startRouterAt(child) : startRouterAtPath(location),
          dioClientProvider.overrideWithValue(client),
          authStateProvider.overrideWith((ref) => _Auth(user)),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: RoutedTestApp(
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
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pumpAndSettle();
  }

  test(
    'auction states honor terminal status, server clock, counts and currency increments',
    () {
      final live = Auction.fromJson(auctionJson());
      expect(live.isLive, isTrue);
      expect(live.totalBids, 12);
      expect(live.minimumNextBid, 101000);
      expect(
        Auction.fromJson(auctionJson(status: 'scheduled')).isUpcoming,
        isTrue,
      );
      expect(
        Auction.fromJson({...auctionJson(), 'status': 'unsold'}).isEnded,
        isTrue,
      );
      expect(
        Auction.fromJson({...auctionJson(), 'status': 'completed'}).isLive,
        isFalse,
      );
      final serverNow = DateTime.now().add(const Duration(hours: 8));
      final shifted = Auction.fromJson({
        ...auctionJson(),
        'server_time': serverNow.toUtc().toIso8601String(),
        'start_time': serverNow
            .subtract(const Duration(hours: 1))
            .toIso8601String(),
        'end_time': serverNow.add(const Duration(hours: 1)).toIso8601String(),
      });
      expect(shifted.isLive, isTrue);
      expect(
        () => Auction.fromJson({...auctionJson(), 'end_time': 'invalid'}),
        throwsFormatException,
      );
    },
  );

  testWidgets('guests can reach Auctions from the Explore tab', (
    tester,
  ) async {
    await open(tester, const SizedBox(), location: '/', scale: 2);
    await tester.tap(find.byIcon(Icons.explore_outlined));
    await settle(tester);
    await tester.tap(find.text('Auctions'));
    await settle(tester);
    expect(find.byType(AuctionListScreen), findsOneWidget);
    expect(find.text(_property.title), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an unverified buyer verifies before bidding opens to them', (
    tester,
  ) async {
    identityVerified = false;
    await open(
      tester,
      const AuctionDetailScreen(auctionPublicId: 'auction-1'),
      user: _buyer,
      scale: 2,
    );
    expect(find.textContaining('Only verified people can bid'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Place bid'), findsNothing);
    final verify = find.widgetWithText(FilledButton, 'Verify your identity');
    await tester.ensureVisible(verify);
    await tester.pumpAndSettle();
    await tester.tap(verify);
    await settle(tester);
    expect(find.byType(MarketplaceVerificationScreen), findsOneWidget);

    // Back from verification, the auction reloads and bidding is open.
    identityVerified = true;
    tester.state<NavigatorState>(find.byType(Navigator).last).pop();
    await settle(tester);
    expect(find.widgetWithText(FilledButton, 'Place bid'), findsOneWidget);
    expect(find.textContaining('Only verified people can bid'), findsNothing);
    expect(requests.where((r) => r.path.endsWith('/bid')), isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'auction list and details fit $brightness at double text size',
      (tester) async {
        await open(
          tester,
          const AuctionListScreen(),
          brightness: brightness,
          scale: 2,
        );
        expect(find.textContaining('12 bids'), findsOneWidget);
        await tester.tap(find.widgetWithText(ChoiceChip, 'Live'));
        await settle(tester);
        expect(requests.last.queryParameters['status'], 'live');
        await tester.scrollUntilVisible(
          find.text('Load more auctions'),
          300,
          scrollable: find
              .byWidgetPredicate(
                (widget) =>
                    widget is Scrollable &&
                    widget.axisDirection == AxisDirection.down,
              )
              .first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Load more auctions'));
        await settle(tester);
        expect(requests.last.queryParameters['page'], 2);
        final requestCount = requests.length;
        await tester.pump(const Duration(seconds: 20));
        await settle(tester);
        expect(
          requests.length,
          requestCount,
          reason: 'Automatic refresh must not discard loaded pages',
        );
        await open(
          tester,
          const AuctionDetailScreen(auctionPublicId: 'auction-1'),
          user: _buyer,
          brightness: brightness,
          scale: 2,
        );
        expect(find.text('12'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Bidder identities are private.'),
          300,
          scrollable: find
              .byWidgetPredicate(
                (widget) =>
                    widget is Scrollable &&
                    widget.axisDirection == AxisDirection.down,
              )
              .first,
        );
        expect(find.text('Bidder identities are private.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('guest and seller cannot submit a bid', (tester) async {
    await open(tester, const AuctionDetailScreen(auctionPublicId: 'auction-1'));
    await tester.ensureVisible(find.text('Sign in to bid'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in to bid'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    await open(
      tester,
      const AuctionDetailScreen(auctionPublicId: 'auction-1'),
      user: _buyer.copyWith(id: 99),
    );
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Owners cannot bid'),
          )
          .onPressed,
      isNull,
    );
    expect(requests.where((request) => request.path.endsWith('/bid')), isEmpty);
  });

  testWidgets(
    'bid failure shows the new server minimum and retries once explicitly',
    (tester) async {
      rejectBid = true;
      await open(
        tester,
        const AuctionDetailScreen(auctionPublicId: 'auction-1'),
        user: _buyer,
        scale: 2,
      );
      await tester.ensureVisible(find.text('Place bid'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Place bid'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Confirm bid'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm bid'));
      await settle(tester);
      expect(
        find.textContaining('Minimum next bid: UGX 102,000'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Confirm bid'),
            )
            .onPressed,
        isNull,
      );
      rejectBid = false;
      await tester.ensureVisible(find.text('Use minimum'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use minimum'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Confirm bid'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm bid'));
      await settle(tester);
      final bids = requests
          .where((request) => request.path.endsWith('/bid'))
          .toList();
      expect(bids.length, 2);
      expect((bids.last.data as Map)['amount'], '102000.00');
      expect(find.textContaining('accepted.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('owner schedules a property auction with amounts and UTC dates', (
    tester,
  ) async {
    await open(
      tester,
      const CreateAuctionScreen(property: _property),
      user: _buyer.copyWith(id: 99),
      scale: 2,
    );
    await tester.scrollUntilVisible(
      find.widgetWithText(FilledButton, 'Schedule auction'),
      300,
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Schedule auction'));
    await settle(tester);
    final request = requests.singleWhere(
      (request) => request.path == '/auctions' && request.method == 'POST',
    );
    final body = request.data as Map;
    expect(body['property_id'], _property.id);
    expect(body['starting_price'], '100000.00');
    expect(body['start_time'].toString().endsWith('Z'), isTrue);
    expect(
      DateTime.parse(
        body['end_time'],
      ).isAfter(DateTime.parse(body['start_time'])),
      isTrue,
    );
    expect(find.byType(AuctionDetailScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
