import 'package:broker_app/features/marketplace/models/marketplace_catalog.dart';
import 'package:broker_app/features/marketplace/repositories/dio_catalog_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'catalog_fixtures.dart';

void main() {
  late Dio dio;
  late DioCatalogRepository repository;
  setUp(() {
    dio = Dio();
    repository = DioCatalogRepository(dio);
  });
  tearDown(() => dio.close(force: true));

  test('countries map to an immutable market list', () async {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          expect(request.method, 'GET');
          expect(request.path, '/marketplace/countries');
          handler.resolve(
            Response(
              requestOptions: request,
              data: {
                'data': [
                  {'code': 'UG', 'name': 'Uganda'},
                ],
              },
            ),
          );
        },
      ),
    );
    final result = await repository.countries();
    expect(result.single.code, 'UG');
    expect(() => result.clear(), throwsUnsupportedError);
  });

  test(
    'catalog maps effective prices, terms, flags and feature overrides',
    () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            expect(request.path, '/marketplace/catalog/UG');
            handler.resolve(
              Response(requestOptions: request, data: {'data': catalogJson()}),
            );
          },
        ),
      );
      final result = await repository.catalog('UG');
      final offer = result.offers.single;
      expect(offer.price, BigInt.from(9000));
      expect(offer.annualPrice, BigInt.from(90000));
      expect(offer.activeListings, 10);
      expect(offer.staffAccounts, 3);
      expect(offer.trialDays, 7);
      expect(offer.features, ['advanced_statistics']);
      expect(result.purchasesEnabled, isTrue);
      expect(result.sandboxCheckoutAvailable, isTrue);
      expect(result.checkoutAvailable, isFalse);
      expect(result.promotionsEnabled, isTrue);
      expect(() => result.offers.clear(), throwsUnsupportedError);
      expect(() => offer.features.clear(), throwsUnsupportedError);
    },
  );

  test(
    'large string amounts and base-price fallback preserve exact currency precision',
    () async {
      final body = catalogJson();
      body['country'] = {'currency_symbol': 'KES', 'currency_decimals': '2'};
      final offer = (body['offers'] as List).single as Map;
      offer.remove('effective_price_minor');
      offer['price_minor'] = '900719925474099101';
      offer.remove('effective_annual_price_minor');
      offer['annual_price_minor'] = '101';
      offer.remove('available_features');
      offer['terms'] = {
        ...Map<String, dynamic>.from(offer['terms'] as Map),
        'features': ['basic_statistics'],
      };
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            handler.resolve(
              Response(requestOptions: request, data: {'data': body}),
            );
          },
        ),
      );
      final result = await repository.catalog('KE');
      expect(
        result.currency!.format(result.offers.single.price),
        'KES 9007199254740991.01',
      );
      expect(
        result.currency!.format(result.offers.single.annualPrice!),
        'KES 1.01',
      );
      expect(result.offers.single.features, ['basic_statistics']);
      expect(
        const CatalogCurrency(
          symbol: 'UGX',
          decimals: 0,
        ).format(BigInt.parse('900719925474099101')),
        'UGX 900,719,925,474,099,101',
      );
    },
  );

  for (final interval in SubscriptionInterval.values) {
    test(
      'checkout sends only server-priced selection, scope and retry key: $interval',
      () async {
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              expect(request.method, 'POST');
              expect(request.path, '/marketplace/subscription-checkouts');
              expect(request.data, {
                'country': 'KE',
                'organization': 'org',
                'plan': 'owner-plus',
                'interval': interval.name,
                'idempotency_key': 'retry-key',
              });
              handler.resolve(
                Response(requestOptions: request, statusCode: 204),
              );
            },
          ),
        );
        await repository.checkout(
          (country: 'KE', organization: 'org'),
          plan: 'owner-plus',
          interval: interval,
          idempotencyKey: 'retry-key',
        );
      },
    );
  }

  test(
    'personal checkout omits organization and trial never sends payment fields',
    () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            if (request.path.endsWith('/trial')) {
              expect(request.data, {'country': 'UG', 'plan': 'owner-plus'});
            } else {
              expect(request.data, {
                'country': 'UG',
                'plan': 'owner-plus',
                'interval': 'monthly',
                'idempotency_key': 'key',
              });
            }
            handler.resolve(Response(requestOptions: request, statusCode: 201));
          },
        ),
      );
      await repository.checkout(
        (country: 'UG', organization: null),
        plan: 'owner-plus',
        interval: SubscriptionInterval.monthly,
        idempotencyKey: 'key',
      );
      await repository.startTrial(country: 'UG', plan: 'owner-plus');
    },
  );

  for (final invalid in [
    {'country': {}, 'offers': {}},
    {
      ...catalogJson(),
      'country': {'currency_symbol': 'UGX', 'currency_decimals': -1},
    },
    {...catalogJson(), 'sandbox_checkout_available': 'true'},
    {
      ...catalogJson(),
      'offers': [
        {
          'name': 'Invalid',
          'kind': 'owner_plan',
          'price_minor': 0.5,
          'terms': {},
        },
      ],
    },
    {
      ...catalogJson(),
      'offers': [
        {
          'name': 'Invalid',
          'kind': 'owner_plan',
          'price_minor': -1,
          'terms': {},
        },
      ],
    },
  ]) {
    test('malformed catalogue cannot enable commands: $invalid', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            handler.resolve(
              Response(requestOptions: request, data: {'data': invalid}),
            );
          },
        ),
      );
      await expectLater(
        repository.catalog('UG'),
        throwsA(isA<CatalogFailure>()),
      );
    });
  }

  for (final status in [422, 500]) {
    test('HTTP $status becomes a safe domain failure', () async {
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
                        ? 'This plan is unavailable.'
                        : 'SQLSTATE /var/www/private',
                  },
                ),
              ),
            );
          },
        ),
      );
      await expectLater(
        repository.startTrial(country: 'UG', plan: 'owner-plus'),
        throwsA(
          isA<CatalogFailure>()
              .having((e) => e.statusCode, 'status', status)
              .having(
                (e) => e.message,
                'message',
                status == 422
                    ? 'This plan is unavailable.'
                    : 'The server is temporarily unavailable. Please try again shortly.',
              ),
        ),
      );
    });
  }
}
