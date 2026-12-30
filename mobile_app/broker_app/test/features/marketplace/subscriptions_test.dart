import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_features_provider.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/marketplace/screens/subscriptions_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Client implements DioClient {
  @override
  final Dio dio = Dio();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth() : super(AuthState());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _overview({
  String status = 'free',
  bool cancelled = false,
  bool enforced = false,
}) => {
  'country': {'name': 'Uganda'},
  'current_plan': {
    'name': status == 'free' ? 'Free Owner' : 'Owner Plus',
    'status': status,
    'ends_at': status == 'free' ? null : '2026-12-20T10:00:00Z',
    'access_until': status == 'free' ? null : '2026-12-23T10:00:00Z',
    'cancelled_at': cancelled ? '2026-12-10T10:00:00Z' : null,
  },
  'next_plan': null,
  'listings': {
    'used': 2,
    'limit': 3,
    'remaining': 1,
    'over_limit': false,
    'enforced': enforced,
  },
  'boosts': {
    'used': 0,
    'allowance': 0,
    'remaining': 0,
    'enabled': false,
    'resets_at': '2027-01-01T00:00:00Z',
  },
  'available_features': ['basic_statistics'],
  'checkout_available': false,
};

Future<void> _pump(
  WidgetTester tester,
  _Client client, {
  SubscriptionsScreen screen = const SubscriptionsScreen(),
}) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        dioClientProvider.overrideWithValue(client),
        appFeaturesProvider.overrideWith(
          (ref) => const AppFeatures(digitalPurchases: true),
        ),
        authStateProvider.overrideWith((ref) => _Auth()),
      ],
      child: MaterialApp(home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'an absent current plan renders without inventing a free subscription',
    (tester) async {
      final client = _Client();
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            final overview = _overview()..['current_plan'] = null;
            handler.resolve(
              Response(
                requestOptions: request,
                data: request.path.endsWith('/overview')
                    ? {'data': overview}
                    : {'data': [], 'last_page': 1},
              ),
            );
          },
        ),
      );
      await _pump(tester, client);
      expect(find.text('No plan configured'), findsNWidgets(2));
      expect(find.text('Free Owner'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'organization account requests stay scoped and switching back reloads personal usage',
    (tester) async {
      final client = _Client();
      final organizations = <String?>[];
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            organizations.add(
              request.queryParameters['organization'] as String?,
            );
            handler.resolve(
              Response(
                requestOptions: request,
                data: request.path.endsWith('/overview')
                    ? {'data': _overview()}
                    : {'data': [], 'last_page': 1},
              ),
            );
          },
        ),
      );
      await _pump(
        tester,
        client,
        screen: const SubscriptionsScreen(
          organization: (id: 'organization-id', name: 'Test Owners'),
        ),
      );
      expect(organizations, ['organization-id', 'organization-id']);
      expect(find.text('Uganda · Test Owners'), findsOneWidget);
      await tester.tap(find.byTooltip('Switch to personal account'));
      await tester.pumpAndSettle();
      expect(organizations, ['organization-id', 'organization-id', null, null]);
      expect(find.text('Uganda · Personal account'), findsOneWidget);
    },
  );

  testWidgets(
    'cancellation refreshes overview and history after confirmation and keeps access dates',
    (tester) async {
      final client = _Client();
      var cancelled = false;
      var cancelRequests = 0;
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            if (request.method == 'POST') {
              expect(
                request.path,
                '/marketplace/subscriptions/trial-id/cancel',
              );
              cancelRequests++;
              cancelled = true;
              handler.resolve(Response(requestOptions: request, data: {}));
            } else if (request.path.endsWith('/overview')) {
              handler.resolve(
                Response(
                  requestOptions: request,
                  data: {
                    'data': _overview(status: 'trialing', cancelled: cancelled),
                  },
                ),
              );
            } else {
              handler.resolve(
                Response(
                  requestOptions: request,
                  data: {
                    'data': [
                      {
                        'public_id': 'trial-id',
                        'plan_name': 'Owner Plus',
                        'country_code': 'UG',
                        'status': 'trialing',
                        'grace_ends_at': '2026-12-23T10:00:00Z',
                        'cancelled_at': cancelled
                            ? '2026-12-10T10:00:00Z'
                            : null,
                      },
                    ],
                    'last_page': 1,
                  },
                ),
              );
            }
          },
        ),
      );
      await _pump(tester, client);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(cancelRequests, 0);
      await tester.tap(find.text('Confirm cancellation'));
      await tester.pumpAndSettle();
      expect(cancelRequests, 1);
      expect(find.text('Cancel'), findsNothing);
      expect(
        find.textContaining('Access through Dec 23, 2026'),
        findsOneWidget,
      );
      expect(
        find.text('Cancelled · existing access is preserved'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'free account shows usage and disabled rollout without offering to pause listings',
    (tester) async {
      final client = _Client();
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            expect(request.queryParameters['country'], 'UG');
            expect(request.queryParameters.containsKey('organization'), false);
            handler.resolve(
              Response(
                requestOptions: request,
                data: request.path.endsWith('/overview')
                    ? {'data': _overview()}
                    : {'data': [], 'last_page': 1},
              ),
            );
          },
        ),
      );
      await _pump(tester, client);
      expect(find.text('Free Owner'), findsOneWidget);
      expect(find.text('2 / 3'), findsOneWidget);
      expect(find.text('0 / 0'), findsOneWidget);
      expect(
        find.textContaining('Listing limits are not currently enforced'),
        findsOneWidget,
      );
      expect(find.text('Choose active listings'), findsNothing);
      expect(find.text('Compare owner plans'), findsOneWidget);
      expect(find.textContaining('No payment will be taken'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'grace shows access period but no boost reservation and supports history pagination',
    (tester) async {
      final client = _Client();
      final requestedPages = <int>[];
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            if (request.path.endsWith('/overview')) {
              handler.resolve(
                Response(
                  requestOptions: request,
                  data: {'data': _overview(status: 'grace', enforced: true)},
                ),
              );
            } else {
              requestedPages.add(request.queryParameters['page'] as int);
              handler.resolve(
                Response(
                  requestOptions: request,
                  data: {'data': [], 'last_page': 2},
                ),
              );
            }
          },
        ),
      );
      await _pump(tester, client);
      expect(find.text('Grace period'), findsOneWidget);
      expect(
        find.textContaining('New included boosts are unavailable during grace'),
        findsOneWidget,
      );
      expect(find.text('Choose active listings'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(requestedPages, [1, 2]);
      expect(find.text('Page 2 of 2'), findsOneWidget);
    },
  );

  testWidgets(
    'failed overview can be retried instead of inventing a free plan',
    (tester) async {
      final client = _Client();
      var fail = true;
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            if (request.path.endsWith('/overview') && fail) {
              handler.reject(DioException(requestOptions: request));
            } else {
              handler.resolve(
                Response(
                  requestOptions: request,
                  data: request.path.endsWith('/overview')
                      ? {'data': _overview()}
                      : {'data': [], 'last_page': 1},
                ),
              );
            }
          },
        ),
      );
      await _pump(tester, client);
      expect(find.text('Free Owner'), findsNothing);
      fail = false;
      expect(find.text('Could not load subscriptions.'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Free Owner'), findsOneWidget);
    },
  );
}
