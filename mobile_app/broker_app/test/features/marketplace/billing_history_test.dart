import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/storage/storage_service.dart';
import 'package:broker_app/features/marketplace/screens/billing_history_screen.dart';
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
  testWidgets(
    'MarzPay sandbox records are labelled and do not offer unsupported cancellation',
    (tester) async {
      final client = _Client();
      final dio = Dio();
      when(() => client.dio).thenReturn(dio);
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            expect(request.method, 'GET');
            final record = {
              'public_id': 'marzpay-payment',
              'purpose': 'subscription',
              'provider': 'marzpay_sandbox',
              'sandbox': true,
              'can_cancel': false,
              'amount_minor': 10000,
              'currency': 'UGX',
              'currency_decimals': 0,
              'refunded_minor': 0,
              'status': 'pending',
              'refunds': [],
            };
            handler.resolve(
              Response(
                requestOptions: request,
                data: request.path.endsWith('marzpay-payment')
                    ? {'data': record}
                    : {
                        'data': [record],
                        'last_page': 1,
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
            storageServiceProvider.overrideWithValue(storage),
          ],
          child: const MaterialApp(home: BillingHistoryScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('DEVELOPMENT TEST — no real charge'),
        findsOneWidget,
      );
      await tester.tap(find.text('subscription · pending'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('DEVELOPMENT TEST — no real payment'),
        findsOneWidget,
      );
      expect(find.text('Cancel pending checkout'), findsNothing);
    },
  );

  testWidgets(
    'failed cancellation shows actionable feedback and keeps the receipt',
    (tester) async {
      final client = _Client();
      final dio = Dio();
      when(() => client.dio).thenReturn(dio);
      var attempts = 0;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            final record = {
              'public_id': 'payment',
              'purpose': 'promotion',
              'status': 'pending',
              'provider': 'mock',
              'currency': 'UGX',
              'currency_decimals': 0,
              'amount_minor': 10000,
              'refunded_minor': 0,
              'sandbox': true,
              'refunds': [],
            };
            if (request.method == 'POST') {
              attempts++;
              handler.reject(
                DioException(
                  requestOptions: request,
                  type: DioExceptionType.badResponse,
                  response: Response(
                    requestOptions: request,
                    statusCode: 422,
                    data: {'message': 'This checkout cannot be cancelled.'},
                  ),
                ),
              );
            } else {
              handler.resolve(
                Response(
                  requestOptions: request,
                  data: request.path.endsWith('/payment')
                      ? {'data': record}
                      : {
                          'data': [record],
                          'last_page': 1,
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
            storageServiceProvider.overrideWithValue(storage),
          ],
          child: const MaterialApp(home: BillingHistoryScreen()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('promotion · pending'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel pending checkout'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep checkout'));
      await tester.pumpAndSettle();
      expect(attempts, 0);
      for (var attempt = 1; attempt <= 2; attempt++) {
        await tester.tap(find.text('Cancel pending checkout'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cancel checkout'));
        await tester.pumpAndSettle();
        expect(attempts, attempt);
        expect(find.text('This checkout cannot be cancelled.'), findsOneWidget);
        expect(find.textContaining('Status: pending'), findsOneWidget);
        // Allow the first notice to close before repeating the same error.
        await tester.pump(const Duration(seconds: 6));
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets(
    'pending checkout cancellation is confirmed and displays server status',
    (tester) async {
      final client = _Client();
      final dio = Dio();
      when(() => client.dio).thenReturn(dio);
      var cancellations = 0;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            final record = {
              'public_id': 'payment-id',
              'purpose': 'promotion',
              'provider': 'mock',
              'sandbox': true,
              'amount_minor': 101,
              'currency': 'KES',
              'currency_decimals': 2,
              'refunded_minor': 0,
              'status': cancellations == 0 ? 'pending' : 'cancelled',
              'refunds': [],
            };
            if (request.method == 'POST') {
              expect(request.path, '/marketplace/payments/payment-id/cancel');
              cancellations++;
              handler.resolve(
                Response(requestOptions: request, statusCode: 204),
              );
            } else {
              handler.resolve(
                Response(
                  requestOptions: request,
                  data: request.path.endsWith('payment-id')
                      ? {'data': record}
                      : {
                          'data': [record],
                          'last_page': 1,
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
            storageServiceProvider.overrideWithValue(storage),
          ],
          child: const MaterialApp(home: BillingHistoryScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('KES 1.01'), findsOneWidget);
      await tester.tap(find.text('promotion · pending'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel pending checkout'));
      await tester.pumpAndSettle();
      expect(cancellations, 0);
      await tester.tap(find.text('Cancel checkout'));
      await tester.pumpAndSettle();
      expect(cancellations, 1);
      expect(find.textContaining('Status: cancelled'), findsOneWidget);
      expect(find.text('Cancel pending checkout'), findsNothing);
    },
  );
}
