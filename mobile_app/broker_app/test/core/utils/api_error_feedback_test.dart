import 'dart:io';
import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

DioException response(int status, Object data) => DioException(
  requestOptions: RequestOptions(path: '/example'),
  type: DioExceptionType.badResponse,
  response: Response(
    requestOptions: RequestOptions(path: '/example'),
    statusCode: status,
    data: data,
  ),
);

void main() {
  test('login failures show the same message for email and password', () {
    const message = 'These credentials do not match our records.';
    final error = response(422, {
      'message': message,
      'errors': {
        'identifier': [message],
      },
    });
    for (final failure in [
      error,
      'Invalid credentials',
      'Invalid credentials.',
    ]) {
      expect(
        ApiErrorHandler.getErrorMessage(failure),
        'Incorrect email or password',
      );
    }
  });

  test(
    'validation and business requirements stay actionable and deduplicate',
    () {
      final error = response(422, {
        'errors': {
          'verification': [
            'Approve the host identity.',
            'Confirm the listing location.',
          ],
          'other': ['Approve the host identity.'],
        },
      });
      expect(
        ApiErrorHandler.getErrorMessage(error),
        'Approve the host identity.\nConfirm the listing location.',
      );
      expect(
        ApiErrorHandler.getErrorMessage(
          response(409, {
            'message': 'Refresh the available rooms before retrying.',
          }),
        ),
        'Refresh the available rooms before retrying.',
      );
    },
  );
  test(
    'server diagnostics are hidden even if the payload supplies a message',
    () {
      expect(
        ApiErrorHandler.getErrorMessage(
          response(500, {
            'message': 'SQLSTATE database statement with private paths',
          }),
        ),
        'The server is temporarily unavailable. Please try again shortly.',
      );
    },
  );
  test('technical exceptions and empty errors have a safe fallback', () {
    for (final error in <Object?>[
      null,
      '',
      StateError('internal state'),
      "type 'String' is not a subtype of type 'num'",
      'DioException [bad response]',
      'SQLSTATE[HY000] connection details',
      'Exception: /var/www/private/app.php',
      '<html>server debug response</html>',
    ]) {
      expect(ApiErrorHandler.getErrorMessage(error), ApiErrorHandler.fallback);
    }
  });
  test('safe domain errors and authentication control codes are preserved', () {
    expect(
      ApiErrorHandler.getErrorMessage(
        const FormatException(
          'The server did not confirm your bid. Refresh before retrying.',
        ),
      ),
      'The server did not confirm your bid. Refresh before retrying.',
    );
    expect(
      ApiErrorHandler.getErrorMessage('OTP_VERIFICATION_REQUIRED'),
      'OTP_VERIFICATION_REQUIRED',
    );
    expect(
      ApiErrorHandler.getErrorMessage(
        'Exception: Your plan has no remaining listing slots.',
      ),
      'Your plan has no remaining listing slots.',
    );
  });
  test('connection failures never reveal server addresses', () {
    final message = ApiErrorHandler.getErrorMessage(
      const SocketException('private-host-name'),
    );
    expect(message, contains('Check your connection'));
    expect(message, isNot(contains('private-host-name')));
  });
}
