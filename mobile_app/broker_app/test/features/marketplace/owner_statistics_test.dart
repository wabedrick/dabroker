import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/marketplace/screens/owner_statistics_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Client extends Mock implements DioClient {}

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth() : super(AuthState());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'a failed next page retries the same query without showing old counts',
    (tester) async {
      final client = _Client();
      final dio = Dio();
      when(() => client.dio).thenReturn(dio);
      var fail = true;
      final pages = <int>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            final page = request.queryParameters['page'] as int;
            pages.add(page);
            expect(request.queryParameters['country'], 'UG');
            expect(request.queryParameters['days'], 30);
            if (page == 2 && fail) {
              handler.reject(
                DioException(
                  requestOptions: request,
                  type: DioExceptionType.receiveTimeout,
                ),
              );
            } else {
              handler.resolve(
                Response(
                  requestOptions: request,
                  data: {
                    'current_page': page,
                    'last_page': 2,
                    'data': [
                      {
                        'id': 'property-$page',
                        'title': 'House page $page',
                        'status': 'approved',
                        'enquiries': '12',
                        'saves': '3',
                      },
                    ],
                  },
                ),
              );
            }
          },
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioClientProvider.overrideWithValue(client),
            authStateProvider.overrideWith((ref) => _Auth()),
          ],
          child: const MaterialApp(home: OwnerStatisticsScreen(country: 'UG')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('House page 1'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Could not load statistics.'), findsOneWidget);
      expect(find.text('House page 1'), findsNothing);
      fail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(pages, [1, 2, 2]);
      expect(find.text('House page 2'), findsOneWidget);
      expect(find.text('approved · 12 enquiries · 3 saves'), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Next'))
            .onPressed,
        isNull,
      );
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets('statistics fit enlarged text in $brightness', (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = _Client();
      final dio = Dio();
      when(() => client.dio).thenReturn(dio);
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            handler.resolve(
              Response(
                requestOptions: request,
                data: {
                  'last_page': 1,
                  'data': [
                    {
                      'id': 'property',
                      'title': 'A long property title in the selected country',
                      'status': 'approved',
                      'enquiries': 12,
                      'saves': 3,
                    },
                  ],
                },
              ),
            );
          },
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioClientProvider.overrideWithValue(client),
            authStateProvider.overrideWith((ref) => _Auth()),
          ],
          child: MaterialApp(
            theme: ThemeData(brightness: brightness),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: const OwnerStatisticsScreen(country: 'UG'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Next'), 120);
      expect(find.text('approved · 12 enquiries · 3 saves'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'organization statistics preserve the selected account when changing dates',
    (tester) async {
      final client = _Client();
      final dio = Dio();
      when(() => client.dio).thenReturn(dio);
      final days = <int>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            expect(request.path, '/owner/statistics');
            expect(request.queryParameters['organization'], 'organization-id');
            expect(request.queryParameters['country'], 'UG');
            days.add(request.queryParameters['days'] as int);
            handler.resolve(
              Response(
                requestOptions: request,
                data: {'data': [], 'current_page': 1, 'last_page': 1},
              ),
            );
          },
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioClientProvider.overrideWithValue(client),
            authStateProvider.overrideWith((ref) => _Auth()),
          ],
          child: const MaterialApp(
            home: OwnerStatisticsScreen(
              country: 'UG',
              organization: 'organization-id',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Organization listings'), findsOneWidget);
      await tester.tap(find.byType(DropdownButton<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Last 7 days').last);
      await tester.pumpAndSettle();
      expect(days, [30, 7]);
    },
  );

  testWidgets(
    'statistics preserve country scope and show server entitlement denial',
    (tester) async {
      final client = _Client();
      final dio = Dio();
      when(() => client.dio).thenReturn(dio);
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            expect(request.path, '/owner/statistics');
            expect(request.queryParameters, {
              'country': 'UG',
              'days': 30,
              'page': 1,
            });
            handler.reject(
              DioException(
                requestOptions: request,
                response: Response(requestOptions: request, statusCode: 403),
              ),
            );
          },
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioClientProvider.overrideWithValue(client),
            authStateProvider.overrideWith((ref) => _Auth()),
          ],
          child: const MaterialApp(home: OwnerStatisticsScreen(country: 'UG')),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Advanced statistics are not included in your current plan for this country.',
        ),
        findsOneWidget,
      );
      expect(find.text('Could not load statistics. Retry'), findsNothing);
    },
  );
}
