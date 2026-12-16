import 'package:broker_app/features/marketplace/models/owner_statistics.dart';
import 'package:broker_app/features/marketplace/repositories/dio_owner_statistics_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Dio dio;
  late DioOwnerStatisticsRepository repository;
  setUp(() {
    dio = Dio();
    repository = DioOwnerStatisticsRepository(dio);
  });
  tearDown(() => dio.close(force: true));

  for (final organization in [null, 'organization']) {
    test(
      'statistics preserve account, country, range and page: $organization',
      () async {
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              expect(request.method, 'GET');
              expect(request.path, '/owner/statistics');
              expect(request.queryParameters, {
                'country': 'UG',
                'days': 90,
                'page': 2,
                if (organization != null) 'organization': organization,
              });
              handler.resolve(
                Response(
                  requestOptions: request,
                  data: {
                    'current_page': '2',
                    'last_page': '3',
                    'data': [
                      {
                        'id': 'property',
                        'title': 'Kampala house',
                        'status': 'approved',
                        'enquiries': '12',
                        'saves': '3',
                      },
                    ],
                  },
                ),
              );
            },
          ),
        );
        final result = await repository.fetch(
          (country: 'UG', organization: organization),
          days: 90,
          page: 2,
        );
        expect(result.page, 2);
        expect(result.lastPage, 3);
        expect(result.items.single.enquiries, 12);
        expect(result.items.single.saves, 3);
        expect(() => result.items.clear(), throwsUnsupportedError);
      },
    );
  }

  test(
    'older responses without current_page keep the requested page',
    () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            handler.resolve(
              Response(
                requestOptions: request,
                data: {'data': [], 'last_page': 3},
              ),
            );
          },
        ),
      );
      final result = await repository.fetch(
        (country: 'KE', organization: null),
        days: 30,
        page: 2,
      );
      expect(result.page, 2);
      expect(result.items, isEmpty);
    },
  );

  for (final invalid in [
    {'data': {}, 'last_page': 1},
    {'data': [], 'last_page': 0},
    {'data': [], 'last_page': 1, 'current_page': -1},
    {
      'data': [
        {
          'id': 'p',
          'title': 'House',
          'status': 'approved',
          'enquiries': -1,
          'saves': 3,
        },
      ],
      'last_page': 1,
    },
    {
      'data': [
        {
          'id': 'p',
          'title': 'House',
          'status': 'approved',
          'enquiries': 'not a count',
          'saves': 3,
        },
      ],
      'last_page': 1,
    },
  ]) {
    test(
      'malformed statistics fail rather than inventing counts: $invalid',
      () async {
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              handler.resolve(Response(requestOptions: request, data: invalid));
            },
          ),
        );
        await expectLater(
          repository.fetch(
            (country: 'UG', organization: null),
            days: 30,
            page: 1,
          ),
          throwsA(isA<OwnerStatisticsFailure>()),
        );
      },
    );
  }

  for (final status in [403, 500]) {
    test('HTTP $status maps to a safe domain failure with access status', () async {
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
                    'message': status == 403
                        ? 'This account does not have advanced statistics for this country.'
                        : 'SQLSTATE /var/www/private',
                  },
                ),
              ),
            );
          },
        ),
      );
      await expectLater(
        repository.fetch(
          (country: 'UG', organization: null),
          days: 30,
          page: 1,
        ),
        throwsA(
          isA<OwnerStatisticsFailure>()
              .having((error) => error.accessDenied, 'denied', status == 403)
              .having(
                (error) => error.message,
                'message',
                status == 403
                    ? 'This account does not have advanced statistics for this country.'
                    : 'The server is temporarily unavailable. Please try again shortly.',
              ),
        ),
      );
    });
  }

  test(
    'network timeout retains transport meaning without exposing Dio',
    () async {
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
        repository.fetch(
          (country: 'UG', organization: null),
          days: 30,
          page: 1,
        ),
        throwsA(
          isA<OwnerStatisticsFailure>().having(
            (error) => error.message,
            'message',
            contains('Connection timed out'),
          ),
        ),
      );
    },
  );
}
