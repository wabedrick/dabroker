import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/storage/storage_service.dart';
import 'package:broker_app/features/marketplace/screens/promotion_packages_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Client extends Mock implements DioClient {}
class _Storage extends Mock implements StorageService {}

void main() {
  late StorageService storage;
  setUp(() {
    storage = _Storage();
    when(storage.getAuthToken).thenAnswer((_) async => null);
  });
  testWidgets('uses country precision and retries pending checkout with the same key', (tester) async {
    final client = _Client();
    final dio = Dio();
    when(() => client.dio).thenReturn(dio);
    final keys = <String>[];
    dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      if (request.method == 'POST') {
        expect(request.data['package'], 'test-package');
        expect(request.data.containsKey('amount_minor'), false);
        keys.add(request.data['idempotency_key'] as String);
        if (keys.length == 1) {
          handler.reject(DioException(requestOptions: request, type: DioExceptionType.connectionTimeout));
        } else { handler.resolve(Response(requestOptions: request, data: {'data': {}})); }
      } else if (request.path.endsWith('promotion-catalog')) {
        handler.resolve(Response(requestOptions: request, data: {'data': {
          'country': {'currency': 'KES', 'currency_decimals': 2}, 'sandbox_checkout_available': true,
          'offers': [{'code': 'test-package', 'name': 'Test package', 'price_minor': 125050,
            'terms': {'duration_days': 3, 'placement': 'featured'}}],
        }}));
      } else { handler.resolve(Response(requestOptions: request, data: {'data': [], 'last_page': 1})); }
    }));
    await tester.pumpWidget(ProviderScope(overrides: [dioClientProvider.overrideWithValue(client), storageServiceProvider.overrideWithValue(storage)],
      child: const MaterialApp(home: PromotionPackagesScreen(propertyId: 'property-id'))));
    await tester.pumpAndSettle();
    expect(find.text('KES 1250.50 · 3 days'), findsOneWidget);
    await tester.tap(find.text('Prepare test checkout'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prepare test checkout'));
    await tester.pumpAndSettle();
    expect(keys, hasLength(2));
    expect(keys.first, keys.last);
    expect(find.text('Billing history'), findsOneWidget);
  });

  testWidgets('disabled checkout still allows package browsing', (tester) async {
    final client = _Client();
    final dio = Dio();
    when(() => client.dio).thenReturn(dio);
    dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      expect(request.method, 'GET');
      handler.resolve(Response(requestOptions: request, data: {'data': {
        'country': {'currency': 'UGX', 'currency_decimals': 0}, 'offers': [], 'sandbox_checkout_available': false,
      }}));
    }));
    await tester.pumpWidget(ProviderScope(overrides: [dioClientProvider.overrideWithValue(client)],
      child: const MaterialApp(home: PromotionPackagesScreen(propertyId: 'property-id'))));
    await tester.pumpAndSettle();
    expect(find.text('Purchases are not currently available.'), findsOneWidget);
    expect(find.text('Prepare test checkout'), findsNothing);
  });
}
