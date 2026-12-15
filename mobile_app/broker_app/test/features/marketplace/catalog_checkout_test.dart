import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/marketplace/screens/marketplace_catalog_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'catalog_fixtures.dart';
import 'subscription_fixtures.dart';

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth() : super(AuthState());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Client implements DioClient {
  @override
  final Dio dio = Dio();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pumpCatalog(
  WidgetTester tester,
  _Client client, {
  MarketplaceCatalogScreen screen = const MarketplaceCatalogScreen(),
}) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        dioClientProvider.overrideWithValue(client),
        authStateProvider.overrideWith((ref) => _Auth()),
      ],
      child: MaterialApp(home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'uncertain checkout retries the same scoped selection and opens billing',
    (tester) async {
      final client = _Client();
      final keys = <String>[];
      RequestInterceptorHandler? pending;
      RequestOptions? pendingRequest;
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            if (request.method == 'POST') {
              expect(request.path, '/marketplace/subscription-checkouts');
              expect(request.data['country'], 'UG');
              expect(request.data['organization'], 'owners');
              expect(request.data['plan'], 'owner-plus');
              expect(request.data['interval'], 'monthly');
              expect(request.data.containsKey('amount_minor'), isFalse);
              keys.add(request.data['idempotency_key'] as String);
              if (keys.length == 1) {
                pending = handler;
                pendingRequest = request;
              } else {
                handler.resolve(
                  Response(requestOptions: request, statusCode: 204),
                );
              }
            } else {
              final data = request.path == '/marketplace/countries'
                  ? {
                      'data': [
                        {'code': 'UG', 'name': 'Uganda'},
                        {'code': 'KE', 'name': 'Kenya'},
                      ],
                    }
                  : request.path == '/marketplace/payments'
                  ? {'data': [], 'last_page': 1}
                  : {'data': catalogJson()};
              handler.resolve(Response(requestOptions: request, data: data));
            }
          },
        ),
      );
      await _pumpCatalog(
        tester,
        client,
        screen: const MarketplaceCatalogScreen(
          initialOrganization: (id: 'owners', name: 'Owners'),
        ),
      );
      expect(find.textContaining('free trial'), findsNothing);
      await tester.tap(
        find.text('Development monthly checkout · no real charge'),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DropdownButton<String>>(find.byType(DropdownButton<String>))
            .onChanged,
        isNull,
      );
      pending!.reject(
        DioException(
          requestOptions: pendingRequest!,
          type: DioExceptionType.receiveTimeout,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Connection timed out'), findsOneWidget);
      await tester.tap(
        find.text('Development monthly checkout · no real charge'),
      );
      await tester.pumpAndSettle();
      expect(keys, hasLength(2));
      expect(keys.first, keys.last);
      expect(find.text('Billing history'), findsOneWidget);
    },
  );

  testWidgets(
    'personal free trial opens subscription usage with the selected country',
    (tester) async {
      final client = _Client();
      var trials = 0;
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            Object data;
            if (request.method == 'POST') {
              expect(request.path, '/marketplace/subscriptions/trial');
              expect(request.data, {'country': 'KE', 'plan': 'owner-plus'});
              trials++;
              data = {};
            } else if (request.path == '/marketplace/countries') {
              data = {
                'data': [
                  {'code': 'KE', 'name': 'Kenya'},
                ],
              };
            } else if (request.path.endsWith('/overview')) {
              expect(request.queryParameters, {'country': 'KE'});
              data = {'data': subscriptionOverviewJson()};
            } else if (request.path == '/marketplace/subscriptions') {
              expect(request.queryParameters, {'country': 'KE', 'page': 1});
              data = {'data': [], 'last_page': 1};
            } else {
              data = {'data': catalogJson()};
            }
            handler.resolve(Response(requestOptions: request, data: data));
          },
        ),
      );
      await _pumpCatalog(
        tester,
        client,
        screen: const MarketplaceCatalogScreen(initialCountry: 'KE'),
      );
      await tester.tap(
        find.text('Start 7-day free trial · no automatic charge'),
      );
      await tester.pumpAndSettle();
      expect(trials, 1);
      expect(find.text('My subscriptions'), findsOneWidget);
    },
  );

  testWidgets('active-listing selection preserves the chosen organization', (
    tester,
  ) async {
    final client = _Client();
    var selections = 0;
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          Object data;
          if (request.path == '/marketplace/countries') {
            data = {
              'data': [
                {'code': 'UG', 'name': 'Uganda'},
              ],
            };
          } else if (request.path.endsWith('/listing-selection')) {
            selections++;
            expect(request.queryParameters, {
              'country': 'UG',
              'organization': 'owners',
            });
            data = {
              'data': {'limit': 1, 'properties': []},
            };
          } else {
            data = {'data': catalogJson()};
          }
          handler.resolve(Response(requestOptions: request, data: data));
        },
      ),
    );
    await _pumpCatalog(
      tester,
      client,
      screen: const MarketplaceCatalogScreen(
        initialOrganization: (id: 'owners', name: 'Owners'),
      ),
    );
    await tester.tap(find.text('Choose active listings'));
    await tester.pumpAndSettle();
    expect(selections, 1);
  });
}
