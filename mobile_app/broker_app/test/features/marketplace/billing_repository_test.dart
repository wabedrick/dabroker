import 'package:broker_app/features/marketplace/models/billing.dart';
import 'package:broker_app/features/marketplace/models/marketplace_money.dart';
import 'package:broker_app/features/marketplace/repositories/dio_billing_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _payment() => {
  'public_id': 'payment',
  'purpose': 'subscription',
  'status': 'pending',
  'provider': 'mock',
  'amount_minor': '900719925474099101',
  'currency': 'KES',
  'currency_decimals': '2',
  'sandbox': true,
  'refunded_minor': '101',
  'refunds': [
    {'amount_minor': '101', 'reason': 'Adjustment'},
  ],
};

void main() {
  late Dio dio;
  late DioBillingRepository repository;
  setUp(() {
    dio = Dio();
    repository = DioBillingRepository(dio);
  });
  tearDown(() => dio.close(force: true));

  test(
    'history sends the page and maps immutable exact payment values',
    () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            expect(request.method, 'GET');
            expect(request.path, '/marketplace/payments');
            expect(request.queryParameters, {'page': 2});
            handler.resolve(
              Response(
                requestOptions: request,
                data: {
                  'data': [_payment()],
                  'last_page': '3',
                },
              ),
            );
          },
        ),
      );
      final page = await repository.history(page: 2);
      expect(page.lastPage, 3);
      expect(page.payments.single.amount.formatted, 'KES 9007199254740991.01');
      expect(page.payments.single.isDevelopmentTest, isTrue);
      expect(() => page.payments.clear(), throwsUnsupportedError);
    },
  );

  test('receipt maps refunds and server cancellation capability', () async {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          expect(request.path, '/marketplace/payments/payment');
          handler.resolve(
            Response(
              requestOptions: request,
              data: {
                'data': {..._payment(), 'can_cancel': false},
              },
            ),
          );
        },
      ),
    );
    final receipt = await repository.receipt('payment');
    expect(receipt.refunded.formatted, 'KES 1.01');
    expect(receipt.refunds.single.amount.formatted, 'KES 1.01');
    expect(receipt.refunds.single.reason, 'Adjustment');
    expect(receipt.supportsCancellation, isFalse);
    expect(() => receipt.refunds.clear(), throwsUnsupportedError);
  });

  test(
    'cancel posts only the payment reference and accepts an empty reply',
    () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            expect(request.method, 'POST');
            expect(request.path, '/marketplace/payments/payment/cancel');
            expect(request.data, isNull);
            handler.resolve(Response(requestOptions: request, statusCode: 204));
          },
        ),
      );
      await repository.cancel('payment');
    },
  );

  test('a different receipt reference is rejected', () async {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          handler.resolve(
            Response(requestOptions: request, data: {'data': _payment()}),
          );
        },
      ),
    );
    await expectLater(
      repository.receipt('other'),
      throwsA(isA<BillingFailure>()),
    );
  });

  test('hosted receipt schema does not include the payment provider', () async {
    final record = _payment()..remove('provider');
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          handler.resolve(
            Response(requestOptions: request, data: {'data': record}),
          );
        },
      ),
    );
    final receipt = await repository.receipt('payment');
    expect(receipt.payment.id, 'payment');
    expect(receipt.supportsCancellation, isTrue);
  });

  for (final invalid in [
    {'data': {}},
    {
      'data': [_payment()],
      'last_page': 0,
    },
    {
      'data': [
        {..._payment(), 'amount_minor': 1.5},
      ],
    },
    {
      'data': [
        {..._payment(), 'currency_decimals': -1},
      ],
    },
    {
      'data': [
        {..._payment(), 'currency_decimals': 100},
      ],
    },
    {
      'data': [
        {..._payment(), 'status': null},
      ],
    },
  ]) {
    test('malformed financial data fails safely: $invalid', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            handler.resolve(Response(requestOptions: request, data: invalid));
          },
        ),
      );
      await expectLater(
        repository.history(page: 1),
        throwsA(
          isA<BillingFailure>().having(
            (e) => e.message,
            'message',
            'Could not read the payment record. Please refresh and try again.',
          ),
        ),
      );
    });
  }

  for (final status in [422, 500]) {
    test(
      'HTTP $status preserves safe feedback and hides server diagnostics',
      () async {
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              handler.reject(
                DioException(
                  requestOptions: request,
                  type: DioExceptionType.badResponse,
                  response: Response(
                    requestOptions: request,
                    statusCode: status,
                    data: {
                      'message': status == 422
                          ? 'This payment cannot be cancelled.'
                          : 'SQLSTATE /var/www/private',
                    },
                  ),
                ),
              );
            },
          ),
        );
        await expectLater(
          repository.cancel('payment'),
          throwsA(
            isA<BillingFailure>()
                .having((e) => e.statusCode, 'status', status)
                .having(
                  (e) => e.message,
                  'message',
                  status == 422
                      ? 'This payment cannot be cancelled.'
                      : 'The server is temporarily unavailable. Please try again shortly.',
                ),
          ),
        );
      },
    );
  }

  test('timeout is a domain failure without leaking Dio', () async {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          handler.reject(
            DioException(
              requestOptions: request,
              type: DioExceptionType.receiveTimeout,
            ),
          );
        },
      ),
    );
    await expectLater(
      repository.receipt('payment'),
      throwsA(
        isA<BillingFailure>().having(
          (e) => e.message,
          'message',
          contains('Connection timed out'),
        ),
      ),
    );
  });

  test(
    'money formats negative, zero and unknown precision without rounding',
    () {
      MarketplaceMoney amount(String value, int? decimals) => MarketplaceMoney(
        minorUnits: BigInt.parse(value),
        currency: 'UGX',
        decimals: decimals,
      );
      expect(amount('-1', 2).formatted, 'UGX -0.01');
      expect(amount('0', 2).formatted, 'UGX 0.00');
      expect(amount('10000', 0).formatted, 'UGX 10000');
      expect(amount('101', null).formatted, 'UGX 101 minor units');
    },
  );
}
