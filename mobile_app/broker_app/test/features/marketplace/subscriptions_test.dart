import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/marketplace/screens/subscriptions_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Client extends Mock implements DioClient {}

void main() {
  testWidgets('cancellation reloads history and preserves the displayed access period', (tester) async {
    final client = _Client();
    final dio = Dio();
    when(() => client.dio).thenReturn(dio);
    var cancelled = false;
    var cancelRequests = 0;
    dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      if (request.method == 'POST') {
        expect(request.path, '/marketplace/subscriptions/trial-id/cancel');
        cancelRequests++;
        cancelled = true;
        handler.resolve(Response(requestOptions: request, data: {}));
      } else {
        handler.resolve(Response(requestOptions: request, data: {'data': [
          {'public_id': 'trial-id', 'plan_name': 'Owner Plus', 'country_code': 'UG',
            'status': 'trialing', 'grace_ends_at': '2026-12-20T10:00:00Z',
            'cancelled_at': cancelled ? '2026-12-04T10:00:00Z' : null},
        ]}));
      }
    }));
    await tester.pumpWidget(ProviderScope(overrides: [dioClientProvider.overrideWithValue(client)],
      child: const MaterialApp(home: SubscriptionsScreen())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(cancelRequests, 1);
    expect(find.text('Cancel'), findsNothing);
    expect(find.textContaining('Access through'), findsOneWidget);
    expect(find.textContaining('Cancelled'), findsOneWidget);
  });
}
