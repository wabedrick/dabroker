import 'package:broker_app/core/errors/request_failure.dart';
import 'package:broker_app/features/bookings/repositories/booking_api_client.dart';
import 'package:broker_app/features/bookings/repositories/booking_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

DioException rejection(int status, Object body) {
  final request = RequestOptions(path: '/bookings/7');
  return DioException(
    requestOptions: request,
    type: DioExceptionType.badResponse,
    response: Response(requestOptions: request, statusCode: status, data: body),
  );
}

void main() {
  test('server validation keeps its message, status and field errors', () {
    final failure = RequestFailure.from(
      rejection(422, {
        'message': 'The given data was invalid.',
        'errors': {
          'check_in': ['Choose a future date.'],
          'guests': 'Too many guests.',
        },
      }),
    );
    expect(failure.statusCode, 422);
    expect(failure.fieldErrors, {
      'check_in': ['Choose a future date.'],
      'guests': ['Too many guests.'],
    });
    expect(failure.message, contains('Choose a future date.'));
    expect('$failure', failure.message);
  });

  test('server diagnostics never reach the message', () {
    final failure = RequestFailure.from(
      rejection(500, {'message': 'SQLSTATE[42S02]: table missing'}),
    );
    expect(failure.statusCode, 500);
    expect(failure.message, isNot(contains('SQLSTATE')));
  });

  test('read failures and existing failures are handled', () {
    expect(
      RequestFailure.from(const FormatException('Invalid booking')).message,
      'Invalid booking',
    );
    const existing = RequestFailure('Already typed', statusCode: 409);
    expect(identical(RequestFailure.from(existing), existing), isTrue);
  });

  test('repositories throw RequestFailure instead of strings', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.invalid'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) => handler.reject(
          DioException(
            requestOptions: request,
            type: DioExceptionType.badResponse,
            response: Response(
              requestOptions: request,
              statusCode: 409,
              data: {'message': 'This booking was already decided.'},
            ),
          ),
        ),
      ),
    );
    final repository = BookingRepository(BookingApiClient(dio));
    await expectLater(
      repository.getBooking('7'),
      throwsA(
        isA<RequestFailure>()
            .having((f) => f.statusCode, 'status', 409)
            .having(
              (f) => f.message,
              'message',
              'This booking was already decided.',
            ),
      ),
    );
  });
}
