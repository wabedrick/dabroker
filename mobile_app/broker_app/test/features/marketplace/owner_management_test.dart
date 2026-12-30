import 'dart:async';
import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_features_provider.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/marketplace/screens/owner_dashboard_screen.dart';
import 'package:broker_app/features/marketplace/widgets/owner_listing_widgets.dart';
import 'package:broker_app/features/lodgings/providers/lodging_list_provider.dart';
import 'package:broker_app/features/lodgings/screens/host_lodging_list_screen.dart';
import 'package:broker_app/features/properties/providers/owner_property_provider.dart';
import 'package:broker_app/features/properties/screens/owner_property_list_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'subscription_fixtures.dart';

class _Client implements DioClient {
  @override
  final Dio dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth(User? user)
    : super(AuthState(user: user, isAuthenticated: user != null));
  void change(User? user) =>
      state = AuthState(user: user, isAuthenticated: user != null);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

User _user([int id = 1, List<String> roles = const ['owner']]) => User(
  id: id,
  name: 'Demo owner',
  preferredRole: 'owner',
  status: 'active',
  roles: roles,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

void main() {
  late _Client client;
  late _Auth auth;
  late List<RequestOptions> requests;
  var failPlan = false;
  var verified = false;
  var failNext = false;
  var failAvailability = false;
  var available = true;
  var plans = true;
  setUp(() {
    client = _Client();
    auth = _Auth(_user());
    requests = [];
    failPlan = false;
    verified = false;
    failNext = false;
    failAvailability = false;
    available = true;
    plans = true;
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          if ((options.path.endsWith('/overview') && failPlan) ||
              (options.queryParameters['page'] == 2 && failNext) ||
              (options.method == 'PUT' && failAvailability)) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.connectionTimeout,
              ),
            );
            return;
          }
          Object data;
          if (options.path == '/marketplace/verifications') {
            data = {
              'owner_verified': verified,
              'data': [
                {'kind': 'identity', 'status': 'pending'},
              ],
            };
          } else if (options.path.endsWith('/overview')) {
            data = {'data': subscriptionOverviewJson()};
          } else {
            if (options.method == 'PUT') available = false;
            final page = options.queryParameters['page'] ?? 1;
            final listing = <String, dynamic>{
              'id': 'listing-$page',
              'title': 'Demo listing page $page',
              'type': 'land',
              'category': 'rent',
              'status': options.queryParameters['status'] ?? 'approved',
              'is_available': available,
              'price': '500000.00',
              'price_per_night': '50000.00',
              'currency': 'UGX',
              'country': 'UG',
              'city': 'Kampala',
            };
            data = options.method == 'PUT'
                ? {'data': listing}
                : {
                    'data': [listing],
                    'meta': {
                      'current_page': page,
                      'last_page': 2,
                      'per_page': 1,
                      'total': 2,
                    },
                    'links': <String, dynamic>{},
                  };
          }
          handler.resolve(
            Response(requestOptions: options, statusCode: 200, data: data),
          );
        },
      ),
    );
  });
  Future<void> pump(
    WidgetTester tester,
    Widget screen, {
    ThemeMode mode = ThemeMode.light,
    double scale = 1,
  }) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((_) => auth),
          dioClientProvider.overrideWithValue(client),
          appFeaturesProvider.overrideWith(
            (ref) => AppFeatures(digitalPurchases: plans),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData.light(),
          darkTheme: ThemeData.dark(),
          themeMode: mode,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: screen,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'owner dashboard shows independent statuses and retries only failed section',
    (tester) async {
      failPlan = true;
      await pump(tester, const OwnerDashboardScreen());
      expect(find.text('Verification awaiting review'), findsOneWidget);
      expect(find.text('Status could not be loaded.'), findsOneWidget);
      expect(find.text('Owner Plus · active'), findsNothing);
      final verificationRequests = requests
          .where((r) => r.path.endsWith('/verifications'))
          .length;
      failPlan = false;
      await tester.ensureVisible(find.text('Retry'));
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Owner Plus · active'), findsOneWidget);
      expect(
        requests.where((r) => r.path.endsWith('/verifications')).length,
        verificationRequests,
      );
      final query = requests.last.queryParameters;
      expect(query, {'country': 'UG'});
    },
  );
  testWidgets(
    'verified identity wins over pending update and account change discards status',
    (tester) async {
      verified = true;
      await pump(tester, const OwnerDashboardScreen());
      expect(find.text('Verified owner'), findsOneWidget);
      verified = false;
      auth.change(_user(2));
      await tester.pumpAndSettle();
      expect(find.text('Verified owner'), findsNothing);
      expect(find.text('Verification awaiting review'), findsOneWidget);
      auth.change(null);
      await tester.pumpAndSettle();
      expect(find.text('Review verification'), findsNothing);
      expect(
        find.text('Sign in with an owner account to manage listings.'),
        findsOneWidget,
      );
    },
  );
  testWidgets(
    'buyer with preferred owner role cannot fetch owner dashboard data',
    (tester) async {
      auth.change(_user(2, ['buyer']));
      await pump(tester, const OwnerDashboardScreen());
      expect(requests, isEmpty);
      expect(find.text('Manage subscription'), findsNothing);
    },
  );
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets(
      'dashboard and listing card fit narrow screen with large text in $mode',
      (tester) async {
        await pump(tester, const OwnerDashboardScreen(), mode: mode, scale: 2);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(
          MaterialApp(
            theme: mode == ThemeMode.dark
                ? ThemeData.dark()
                : ThemeData.light(),
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 900),
                textScaler: TextScaler.linear(2),
              ),
              child: Scaffold(
                body: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    OwnerListingCard(
                      title:
                          'A long descriptive property title with many words',
                      location: 'Kampala, Uganda',
                      status: 'pending',
                      available: false,
                      price: 'UGX 10,000,000 / month',
                      category: 'rent',
                      onOpen: () {},
                      actions: PopupMenuButton<String>(
                        itemBuilder: (_) => const [],
                      ),
                      buttons: [
                        TextButton(
                          onPressed: () {},
                          child: const Text('Manage rooms'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Awaiting review'), findsOneWidget);
        expect(find.text('Unavailable'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final lodging in [false, true]) {
    testWidgets(
      '${lodging ? 'lodging' : 'property'} inventory loads next page and retries without losing first page',
      (tester) async {
        await pump(
          tester,
          lodging
              ? const HostLodgingListScreen()
              : const OwnerPropertyListScreen(),
        );
        expect(find.text('Demo listing page 1'), findsWidgets);
        expect(
          find.text(lodging ? 'UGX 50,000 / night' : 'UGX 500,000 / month'),
          findsWidgets,
        );
        await tester.scrollUntilVisible(
          find.text('Load more listings').first,
          250,
          scrollable: find.byType(Scrollable).last,
        );
        failNext = true;
        await tester.tap(find.text('Load more listings').first);
        await tester.pumpAndSettle();
        expect(find.text('Demo listing page 1'), findsWidgets);
        await tester.ensureVisible(find.text('Retry').first);
        failNext = false;
        await tester.tap(find.text('Retry').first);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Demo listing page 2').first,
          250,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('Demo listing page 2'), findsWidgets);
        expect(requests.where((r) => r.queryParameters['page'] == 2).length, 2);
      },
    );
  }
  testWidgets(
    'land property keeps promotion and document actions without rooms',
    (tester) async {
      await pump(tester, const OwnerPropertyListScreen());
      await tester.tap(find.byTooltip('Property actions').first);
      await tester.pumpAndSettle();
      expect(find.text('Promote property'), findsOneWidget);
      expect(find.text('Optional property documents'), findsOneWidget);
      expect(find.text('Verify owner account'), findsOneWidget);
      expect(find.text('Manage Rooms'), findsNothing);
      expect(find.text('Delete'), findsOneWidget);
    },
  );
  testWidgets('plans and promotions disappear while they are switched off', (
    tester,
  ) async {
    plans = false;
    await pump(tester, const OwnerDashboardScreen());
    expect(find.text('Verification awaiting review'), findsOneWidget);
    expect(find.text('Plan and subscription'), findsNothing);
    expect(find.textContaining('promote'), findsNothing);
    expect(requests.where((r) => r.path.endsWith('/overview')), isEmpty);
    await pump(tester, const OwnerPropertyListScreen());
    await tester.tap(find.byTooltip('Property actions').first);
    await tester.pumpAndSettle();
    expect(find.text('Promote property'), findsNothing);
    expect(find.text('Delete'), findsOneWidget);
  });
  testWidgets('failed availability request preserves label and allows retry', (
    tester,
  ) async {
    await pump(tester, const HostLodgingListScreen());
    failAvailability = true;
    await tester.tap(find.byTooltip('Lodging actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark unavailable'));
    await tester.pumpAndSettle();
    expect(find.text('Available'), findsOneWidget);
    expect(
      find.text('Could not change availability. Please retry.'),
      findsOneWidget,
    );
    expect(requests.where((r) => r.method == 'PUT').length, 1);
    failAvailability = false;
    await tester.tap(find.byTooltip('Lodging actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark unavailable'));
    await tester.pumpAndSettle();
    expect(find.text('Unavailable'), findsOneWidget);
    expect(requests.where((r) => r.method == 'PUT').length, 2);
  });
  testWidgets('cancelling property deletion does not send a delete request', (
    tester,
  ) async {
    await pump(tester, const OwnerPropertyListScreen());
    await tester.tap(find.byTooltip('Property actions').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete Property'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(requests.where((r) => r.method == 'DELETE'), isEmpty);
    expect(find.text('Demo listing page 1'), findsWidgets);
  });
  testWidgets('property review tabs send their status to the API', (
    tester,
  ) async {
    await pump(tester, const OwnerPropertyListScreen());
    await tester.tap(find.widgetWithText(Tab, 'Pending'));
    await tester.pumpAndSettle();
    expect(
      requests.where((r) => r.queryParameters['status'] == 'pending'),
      isNotEmpty,
    );
    expect(find.text('Awaiting review'), findsWidgets);
    await tester.ensureVisible(find.widgetWithText(Tab, 'Rejected'));
    await tester.tap(find.widgetWithText(Tab, 'Rejected'));
    await tester.pumpAndSettle();
    expect(
      requests.where((r) => r.queryParameters['status'] == 'rejected'),
      isNotEmpty,
    );
    expect(find.textContaining('This listing was not approved.'), findsWidgets);
  });
  test(
    'account switch replaces both inventory feeds and ignores late old owner result',
    () async {
      final first = Completer<Response<dynamic>>();
      client.dio.interceptors.clear();
      var count = 0;
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            count++;
            if (count == 1) {
              handler.resolve(await first.future);
              return;
            }
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'data': [
                    {'id': 'new-owner', 'title': 'New owner listing'},
                  ],
                  'meta': {
                    'current_page': 1,
                    'last_page': 1,
                    'per_page': 20,
                    'total': 1,
                  },
                  'links': <String, dynamic>{},
                },
              ),
            );
          },
        ),
      );
      final container = ProviderContainer(
        overrides: [
          authStateProvider.overrideWith((_) => auth),
          dioClientProvider.overrideWithValue(client),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(ownerPropertiesProvider(null), (_, _) {});
      final hostSub = container.listen(hostLodgingListProvider, (_, _) {});
      addTearDown(sub.close);
      addTearDown(hostSub.close);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      auth.change(_user(2));
      await container.pump();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      first.complete(
        Response(
          requestOptions: RequestOptions(),
          statusCode: 200,
          data: {
            'data': [
              {'id': 'old-owner', 'title': 'Old owner listing'},
            ],
            'meta': {
              'current_page': 1,
              'last_page': 1,
              'per_page': 20,
              'total': 1,
            },
            'links': <String, dynamic>{},
          },
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(
        container.read(ownerPropertiesProvider(null)).items.single.id,
        'new-owner',
      );
      expect(
        container.read(hostLodgingListProvider).items.single.id,
        'new-owner',
      );
    },
  );
}
