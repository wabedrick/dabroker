import 'package:broker_app/features/marketplace/models/subscription.dart';
import 'package:broker_app/features/marketplace/repositories/dio_subscription_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'subscription_fixtures.dart';

void main() {
  const personal = (country: 'UG', organization: null);
  const organization = (country: 'KE', organization: 'organization');
  late Dio dio;
  late DioSubscriptionRepository repository;
  setUp(() {
    dio = Dio();
    repository = DioSubscriptionRepository(dio);
  });
  tearDown(() => dio.close(force: true));

  test(
    'personal overview maps plan dates, benefits and immutable features',
    () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            expect(request.path, '/marketplace/subscriptions/overview');
            expect(request.queryParameters, {'country': 'UG'});
            handler.resolve(
              Response(
                requestOptions: request,
                data: {'data': subscriptionOverviewJson()},
              ),
            );
          },
        ),
      );
      final result = await repository.overview(personal);
      expect(result.plan!.id, 'subscription');
      expect(result.plan!.accessUntil, DateTime.utc(2026, 12, 23, 10));
      expect(result.plan!.prioritySearch, isTrue);
      expect(result.plan!.statusLabel, 'Active');
      expect(result.nextPlan!.name, 'Owner Pro');
      expect(result.listings.canChooseListings, isTrue);
      expect(result.boosts.remaining, 1);
      expect(result.checkoutAvailable, isFalse);
      expect(() => result.features.clear(), throwsUnsupportedError);
    },
  );

  test(
    'null current plan remains absent rather than inventing a free plan',
    () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            handler.resolve(
              Response(
                requestOptions: request,
                data: {
                  'data': {...subscriptionOverviewJson(), 'current_plan': null},
                },
              ),
            );
          },
        ),
      );
      expect((await repository.overview(personal)).plan, isNull);
    },
  );

  test(
    'organization history preserves market, page and cancellation capability',
    () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            expect(request.path, '/marketplace/subscriptions');
            expect(request.queryParameters, {
              'country': 'KE',
              'organization': 'organization',
              'page': 2,
            });
            handler.resolve(
              Response(
                requestOptions: request,
                data: {
                  'last_page': '3',
                  'data': [
                    {
                      'public_id': 'subscription',
                      'plan_name': 'Owner Plus',
                      'country_code': 'KE',
                      'status': 'pending',
                      'can_cancel': false,
                      'grace_ends_at': '2026-12-23T10:00:00+03:00',
                    },
                  ],
                },
              ),
            );
          },
        ),
      );
      final result = await repository.history(organization, page: 2);
      expect(result.lastPage, 3);
      expect(result.entries.single.supportsCancellation, isFalse);
      expect(result.entries.single.graceEndsAt, DateTime.utc(2026, 12, 23, 7));
      expect(() => result.entries.clear(), throwsUnsupportedError);
    },
  );

  test(
    'listing options retain an unconfigured limit',
    () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            expect(
              request.path,
              '/marketplace/subscriptions/listing-selection',
            );
            expect(request.queryParameters, {
              'country': 'KE',
              'organization': 'organization',
            });
            handler.resolve(
              Response(
                requestOptions: request,
                data: {
                  'data': {
                    'limit': null,
                    'properties': [
                      {'id': 'listing', 'title': 'Land', 'is_available': true},
                    ],
                  },
                },
              ),
            );
          },
        ),
      );
      final result = await repository.listingOptions(organization);
      expect(result.limit, isNull);
      expect(result.listings.single.available, isTrue);
      expect(() => result.listings.clear(), throwsUnsupportedError);
    },
  );

  test(
    'selection writes only the scoped IDs; empty selection is explicit',
    () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            expect(request.method, 'PUT');
            expect(
              request.path,
              '/marketplace/subscriptions/listing-selection',
            );
            expect(request.data, {
              'country': 'KE',
              'organization': 'organization',
              'properties': [],
            });
            handler.resolve(Response(requestOptions: request, statusCode: 204));
          },
        ),
      );
      await repository.selectListings(organization, []);
    },
  );

  test(
    'cancel uses the subscription reference and accepts an empty response',
    () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            expect(request.method, 'POST');
            expect(
              request.path,
              '/marketplace/subscriptions/subscription/cancel',
            );
            expect(request.data, isNull);
            handler.resolve(Response(requestOptions: request, statusCode: 204));
          },
        ),
      );
      await repository.cancel('subscription');
    },
  );

  for (final entry in [
    (
      'missing plan',
      <String, dynamic>{
        'country': {'name': 'Uganda'},
      },
    ),
    (
      'invalid features',
      {
        ...subscriptionOverviewJson(),
        'available_features': {'advanced_statistics': true},
      },
    ),
    (
      'invalid allowance',
      {
        ...subscriptionOverviewJson(),
        'boosts': {'used': -1, 'allowance': 2, 'remaining': 1},
      },
    ),
    (
      'invalid date',
      {
        ...subscriptionOverviewJson(),
        'current_plan': {
          'name': 'Owner',
          'status': 'active',
          'ends_at': 'yesterday',
        },
      },
    ),
  ]) {
    test('malformed overview fails safely: ${entry.$1}', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            handler.resolve(
              Response(requestOptions: request, data: {'data': entry.$2}),
            );
          },
        ),
      );
      await expectLater(
        repository.overview(personal),
        throwsA(isA<SubscriptionFailure>()),
      );
    });
  }

  test('duplicate listing references are rejected before selection', () async {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          handler.resolve(
            Response(
              requestOptions: request,
              data: {
                'data': {
                  'limit': 1,
                  'properties': [
                    {'id': 'same', 'title': 'A', 'is_available': true},
                    {'id': 'same', 'title': 'B', 'is_available': false},
                  ],
                },
              },
            ),
          );
        },
      ),
    );
    await expectLater(
      repository.listingOptions(personal),
      throwsA(isA<SubscriptionFailure>()),
    );
  });

  for (final status in [422, 500]) {
    test('HTTP $status exposes safe feedback and a domain status code', () async {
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
                        ? 'Select no more than the current plan listing limit.'
                        : 'SQLSTATE /var/www/private',
                  },
                ),
              ),
            );
          },
        ),
      );
      await expectLater(
        repository.selectListings(personal, ['listing']),
        throwsA(
          isA<SubscriptionFailure>()
              .having((e) => e.statusCode, 'status', status)
              .having(
                (e) => e.message,
                'message',
                status == 422
                    ? 'Select no more than the current plan listing limit.'
                    : 'The server is temporarily unavailable. Please try again shortly.',
              ),
        ),
      );
    });
  }
}
