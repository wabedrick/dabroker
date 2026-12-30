import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/widgets/listing_detail_gallery.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/auctions/models/auction_moment.dart';
import 'package:broker_app/features/auctions/screens/auction_detail_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

User user(int id) => User(
  id: id,
  name: 'Demo bidder',
  preferredRole: 'buyer',
  status: 'active',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

class Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  Auth() : super(AuthState(user: user(1), isAuthenticated: true));
  void change(int? id) => state = AuthState(
    user: id == null ? null : user(id),
    isAuthenticated: id != null,
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class Clock extends StateNotifier<DateTime> implements AuctionClockNotifier {
  Clock() : super(DateTime.now());
  void advance(Duration duration) => state = state.add(duration);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class Client implements DioClient {
  @override
  final Dio dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Client client;
  late Auth auth;
  late Clock clock;
  late List<RequestOptions> requests;
  var failReads = false, failBid = false;
  var currency = 'UGX', viewer = 'leading';
  var minimum = 101000;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    client = Client();
    auth = Auth();
    clock = Clock();
    requests = [];
    failReads = false;
    failBid = false;
    currency = 'UGX';
    viewer = 'leading';
    minimum = 101000;
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          if (options.path.endsWith('/bid')) {
            if (failBid) {
              minimum = 102000;
              handler.reject(
                DioException(
                  requestOptions: options,
                  type: DioExceptionType.receiveTimeout,
                ),
              );
              return;
            }
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 201,
                data: <String, dynamic>{
                  'id': 1,
                  'public_id': 'receipt',
                  'amount': options.data['amount'],
                  'created_at': DateTime.now().toIso8601String(),
                },
              ),
            );
            return;
          }
          if (failReads) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.connectionError,
              ),
            );
            return;
          }
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: <String, dynamic>{
                'id': 1,
                'public_id': 'auction',
                'seller_id': 99,
                'status': 'active',
                'currency': currency,
                'server_time': DateTime.now().toUtc().toIso8601String(),
                'start_time': DateTime.now()
                    .subtract(const Duration(hours: 1))
                    .toUtc()
                    .toIso8601String(),
                'end_time': DateTime.now()
                    .add(const Duration(hours: 2))
                    .toUtc()
                    .toIso8601String(),
                'starting_price': '90000.00',
                'current_price': '100000.00',
                'minimum_next_bid': '$minimum',
                'bid_increment': '1000.00',
                'bid_count': 0,
                'viewer_bid_status': viewer,
                'property': <String, dynamic>{
                  'id': 'property',
                  'title': 'Kampala property auction',
                  'currency': currency,
                  'type': 'land',
                  'category': 'sale',
                },
              },
            ),
          );
        },
      ),
    );
  });
  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((_) => auth),
          dioClientProvider.overrideWithValue(client),
          sharedPreferencesProvider.overrideWithValue(prefs),
          auctionClockProvider.overrideWith((_) => clock),
        ],
        child: MaterialApp(
          home: const AuctionDetailScreen(auctionPublicId: 'auction'),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> bidForm(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Place bid'));
    await tester.tap(find.text('Place bid'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Confirm bid'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'clock ticks update only small countdown subtrees, not the gallery',
    (tester) async {
      await open(tester);
      final before = tester.widget<ListingDetailGallery>(
        find.byType(ListingDetailGallery),
      );
      final count = requests.length;
      clock.advance(const Duration(seconds: 1));
      await tester.pump();
      expect(
        identical(before, tester.widget(find.byType(ListingDetailGallery))),
        true,
      );
      expect(requests.length, count);
    },
  );
  testWidgets(
    'failed refresh keeps auction details and retry updates the personal outcome',
    (tester) async {
      await open(tester);
      failReads = true;
      await tester.tap(find.byTooltip('Refresh auction'));
      await tester.pumpAndSettle();
      expect(find.byType(ListingDetailGallery), findsOneWidget);
      expect(
        find.textContaining('Your last auction update is still shown'),
        findsOneWidget,
      );
      failReads = false;
      viewer = 'outbid';
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Your bid has been outbid.'), findsOneWidget);
    },
  );
  testWidgets(
    'account switch does not retain the previous viewer outcome on failed fetch',
    (tester) async {
      await open(tester);
      expect(find.textContaining('You are currently leading'), findsOneWidget);
      failReads = true;
      auth.change(2);
      await tester.pumpAndSettle();
      expect(find.textContaining('You are currently leading'), findsNothing);
      expect(find.text('Could not load this auction.'), findsOneWidget);
    },
  );
  testWidgets('open bid form disables submission at the deadline', (
    tester,
  ) async {
    await open(tester);
    await bidForm(tester);
    clock.advance(const Duration(hours: 4));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Confirm bid'),
          )
          .onPressed,
      isNull,
    );
    expect(requests.where((r) => r.path.endsWith('/bid')), isEmpty);
  });
  testWidgets('account change clears and disables the old bid form', (
    tester,
  ) async {
    await open(tester);
    await bidForm(tester);
    viewer = 'none';
    auth.change(2);
    await tester.pumpAndSettle();
    expect(find.textContaining('Your account changed'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Confirm bid'), findsNothing);
    expect(requests.where((r) => r.path.endsWith('/bid')), isEmpty);
  });
  testWidgets(
    'uncertain delivery retains the amount and never resubmits automatically',
    (tester) async {
      await open(tester);
      await bidForm(tester);
      failBid = true;
      await tester.tap(find.text('Confirm bid'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Delivery not confirmed'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '101000.00',
      );
      clock.advance(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(requests.where((r) => r.path.endsWith('/bid')).length, 1);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Confirm bid'),
            )
            .onPressed,
        isNull,
      );
    },
  );
  testWidgets('grouped amounts are submitted as explicit decimals', (
    tester,
  ) async {
    await open(tester);
    await bidForm(tester);
    await tester.enterText(find.byType(TextField), '101,000.00');
    await tester.pump();
    await tester.tap(find.text('Confirm bid'));
    await tester.pumpAndSettle();
    expect(
      requests.where((r) => r.path.endsWith('/bid')).single.data['amount'],
      '101000.00',
    );
    expect(find.textContaining('accepted.'), findsOneWidget);
  });
  testWidgets('currency change during preflight prevents a bid', (
    tester,
  ) async {
    await open(tester);
    await bidForm(tester);
    currency = 'USD';
    await tester.tap(find.text('Confirm bid'));
    await tester.pumpAndSettle();
    expect(find.textContaining('currency changed'), findsWidgets);
    expect(requests.where((r) => r.path.endsWith('/bid')), isEmpty);
  });

  testWidgets('a seller has no report button on their own auction', (
    tester,
  ) async {
    auth.change(99);
    await open(tester);
    expect(find.text('Owners cannot bid'), findsOneWidget);
    expect(find.byTooltip('Report this auction'), findsNothing);
  });

  testWidgets('other people can report an auction', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Report this auction'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Fraud or scam'), findsOneWidget);
  });
}
