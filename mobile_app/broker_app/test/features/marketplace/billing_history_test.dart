import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/marketplace/screens/billing_history_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Client extends Mock implements DioClient {}

void main() {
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
          overrides: [dioClientProvider.overrideWithValue(client)],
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
          overrides: [dioClientProvider.overrideWithValue(client)],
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
