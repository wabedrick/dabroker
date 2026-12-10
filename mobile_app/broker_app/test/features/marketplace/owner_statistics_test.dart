import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/marketplace/screens/owner_statistics_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Client extends Mock implements DioClient {}

void main() {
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
          overrides: [dioClientProvider.overrideWithValue(client)],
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
          overrides: [dioClientProvider.overrideWithValue(client)],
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
