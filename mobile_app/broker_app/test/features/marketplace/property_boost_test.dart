import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/marketplace/screens/property_boost_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Client extends Mock implements DioClient {}

void main() {
  testWidgets('retries a reservation with the same key and disables repeat submission after success', (tester) async {
    final client = _Client();
    final dio = Dio();
    when(() => client.dio).thenReturn(dio);
    final keys = <String>[];
    dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      if (request.method == 'GET') {
        expect(request.queryParameters['property'], 'property-id');
        handler.resolve(Response(requestOptions: request, data: {'data': []}));
      } else {
        expect(request.path, '/marketplace/properties/property-id/included-boost');
        keys.add(request.data['idempotency_key'] as String);
        if (keys.length == 1) {
          handler.reject(DioException(requestOptions: request, type: DioExceptionType.connectionTimeout));
        } else { handler.resolve(Response(requestOptions: request, data: {'data': {}})); }
      }
    }));
    await tester.pumpWidget(ProviderScope(overrides: [dioClientProvider.overrideWithValue(client)],
      child: const MaterialApp(home: PropertyBoostScreen(propertyId: 'property-id'))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use included boost'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use included boost'));
    await tester.pumpAndSettle();
    expect(keys.length, 2);
    expect(keys.first, keys.last);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Boost reserved')).onPressed, isNull);
  });
}
