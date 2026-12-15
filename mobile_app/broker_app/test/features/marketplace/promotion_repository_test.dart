import 'package:broker_app/features/marketplace/models/promotion.dart';
import 'package:broker_app/features/marketplace/repositories/dio_promotion_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'promotion_fixtures.dart';

void main() {
  late Dio dio;
  late DioPromotionRepository repository;
  setUp(() {
    dio = Dio();
    repository = DioPromotionRepository(dio);
  });
  tearDown(() => dio.close(force: true));

  test(
    'catalogue maps allowance strings, exact prices and immutable packages',
    () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            expect(
              request.path,
              '/marketplace/properties/property/promotion-catalog',
            );
            handler.resolve(
              Response(
                requestOptions: request,
                data: {'data': promotionCatalogJson()},
              ),
            );
          },
        ),
      );
      final catalog = await repository.catalog('property');
      expect(catalog.title, 'Kampala apartment');
      expect(catalog.boost.remaining, 2);
      expect(catalog.boost.durationDays, 2);
      expect(catalog.boost.canReserve, isTrue);
      expect(catalog.packages.single.price.formatted, 'KES 1250.50');
      expect(catalog.packages.single.placement, 'featured');
      expect(() => catalog.packages.clear(), throwsUnsupportedError);
    },
  );

  test(
    'history sends scope/page and maps string metrics and UTC instants',
    () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            expect(request.path, '/marketplace/promotions');
            expect(request.queryParameters, {
              'property': 'property',
              'page': 2,
            });
            handler.resolve(
              Response(
                requestOptions: request,
                data: {
                  'last_page': '3',
                  'data': [
                    {
                      'public_id': 'campaign',
                      'state': 'active',
                      'starts_at': '2026-12-15T15:00:00+03:00',
                      'ends_at': '2026-12-16T12:00:00Z',
                      'impressions': '12',
                      'views': '3',
                      'enquiries': '1',
                    },
                  ],
                },
              ),
            );
          },
        ),
      );
      final page = await repository.history('property', page: 2);
      expect(page.page, 2);
      expect(page.lastPage, 3);
      expect(page.items.single.impressions, 12);
      expect(page.items.single.startsAt, DateTime.utc(2026, 12, 15, 12));
      expect(() => page.items.clear(), throwsUnsupportedError);
    },
  );

  for (final scheduled in [false, true]) {
    test(
      'reserve and checkout use exact bodies with UTC scheduling: $scheduled',
      () async {
        final start = scheduled
            ? DateTime.parse('2026-12-20T15:30:00+03:00')
            : null;
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              expect(request.method, 'POST');
              final package = request.path.endsWith('/promotion-checkouts');
              expect(
                request.path,
                '/marketplace/properties/property/${package ? 'promotion-checkouts' : 'included-boost'}',
              );
              expect(request.data, {
                'idempotency_key': 'retry-key',
                if (package) 'package': 'featured',
                if (scheduled) 'starts_at': '2026-12-20T12:30:00.000Z',
              });
              handler.resolve(
                Response(requestOptions: request, statusCode: 204),
              );
            },
          ),
        );
        await repository.reserve('property', key: 'retry-key', start: start);
        await repository.checkout(
          'property',
          package: 'featured',
          key: 'retry-key',
          start: start,
        );
      },
    );
  }

  test('unknown currency precision is displayed as minor units', () async {
    final body = promotionCatalogJson();
    body['country'] = {'currency': 'UGX'};
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          handler.resolve(
            Response(requestOptions: request, data: {'data': body}),
          );
        },
      ),
    );
    expect(
      (await repository.catalog('property')).packages.single.price.formatted,
      'UGX 125050 minor units',
    );
  });

  for (final invalid in [
    {
      'included_boost': {'can_reserve': 'true'},
    },
    {
      'included_boost': {'remaining': -1},
    },
    {
      'included_boost': {'resets_at': 'tomorrow'},
    },
    {'offers': {}},
    {
      'country': {'currency': 'UGX'},
      'offers': [
        {
          'code': 'bad',
          'name': 'Bad',
          'price_minor': 1.5,
          'terms': {'duration_days': 1, 'placement': 'search'},
        },
      ],
    },
  ]) {
    test('malformed catalogue fails safely: $invalid', () async {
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
        repository.catalog('property'),
        throwsA(isA<PromotionFailure>()),
      );
    });
  }

  for (final status in [422, 500]) {
    test(
      'HTTP $status preserves actionable feedback and hides diagnostics',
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
                          ? 'This month’s boost allowance is exhausted.'
                          : 'SQLSTATE /var/www/private',
                    },
                  ),
                ),
              );
            },
          ),
        );
        await expectLater(
          repository.reserve('property', key: 'key'),
          throwsA(
            isA<PromotionFailure>()
                .having((error) => error.statusCode, 'status', status)
                .having(
                  (error) => error.message,
                  'message',
                  status == 422
                      ? 'This month’s boost allowance is exhausted.'
                      : 'The server is temporarily unavailable. Please try again shortly.',
                ),
          ),
        );
      },
    );
  }
}
