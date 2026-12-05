import 'dart:convert';
import 'dart:io';

import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/config/app_config.dart';
import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/core/utils/image_helper.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.onFetch);

  final Future<ResponseBody> Function(RequestOptions options) onFetch;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) => onFetch(options);
}

void main() {
  tearDown(AppConfig.resetForTest);

  test('DioClient attaches Bearer token, strips Content-Type for FormData, and expires session on 401', () async {
    String? activeToken = 'secret-sanctum-token';
    var expiredCount = 0;
    RequestOptions? capturedOptions;

    final client = DioClient(
      baseUrl: 'https://dabroker-staging.duckdns.org/api/v1',
      tokenGetter: () async => activeToken,
      onSessionExpired: () {
        expiredCount++;
        activeToken = null;
      },
      httpClientAdapter: _StubAdapter((options) async {
        capturedOptions = options;
        if (options.path == '/profile') {
          return ResponseBody.fromString(
            jsonEncode({'message': 'Unauthenticated.'}),
            401,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        }
        return ResponseBody.fromString(
          jsonEncode({'data': 'ok'}),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      }),
    );

    await client.dio.get('/properties');
    expect(capturedOptions?.headers['Authorization'], 'Bearer secret-sanctum-token');
    expect(
      capturedOptions?.uri.toString(),
      'https://dabroker-staging.duckdns.org/api/v1/properties',
    );

    final form = FormData.fromMap({'caption': 'Front view'});
    await client.dio.post('/owner/properties/abc/media', data: form);
    expect(
      capturedOptions?.headers['Content-Type']?.toString(),
      startsWith('multipart/form-data; boundary='),
    );

    await expectLater(
      client.dio.get('/profile'),
      throwsA(isA<DioException>()),
    );
    expect(expiredCount, 1);
    expect(activeToken, isNull);
  });

  test('ApiErrorHandler formats Laravel validation, HTTP status, and network errors', () {
    final validationError = DioException(
      requestOptions: RequestOptions(path: '/auth/register'),
      type: DioExceptionType.badResponse,
      response: Response(
        requestOptions: RequestOptions(path: '/auth/register'),
        statusCode: 422,
        data: {
          'message': 'The given data was invalid.',
          'errors': {
            'phone': ['The phone has already been taken.'],
            'password': ['The password field must be at least 10 characters.'],
          },
        },
      ),
    );
    expect(
      ApiErrorHandler.getErrorMessage(validationError),
      'The phone has already been taken.\nThe password field must be at least 10 characters.',
    );

    final rateLimited = DioException(
      requestOptions: RequestOptions(path: '/auth/login'),
      type: DioExceptionType.badResponse,
      response: Response(
        requestOptions: RequestOptions(path: '/auth/login'),
        statusCode: 429,
        data: 'Too Many Requests',
      ),
    );
    expect(
      ApiErrorHandler.getErrorMessage(rateLimited),
      'Too many requests. Please wait a moment and try again.',
    );

    final badCert = DioException(
      requestOptions: RequestOptions(path: '/properties'),
      type: DioExceptionType.badCertificate,
    );
    expect(
      ApiErrorHandler.getErrorMessage(badCert),
      'Secure connection failed due to an invalid server certificate.',
    );

    final socketErr = DioException(
      requestOptions: RequestOptions(path: '/properties'),
      type: DioExceptionType.unknown,
      error: const SocketException('Failed host lookup'),
    );
    expect(
      ApiErrorHandler.getErrorMessage(socketErr),
      'Unable to connect to the server. Please check your internet connection.',
    );
  });

  test('ImageHelper.fixUrl resolves relative, local, and http staging URLs to HTTPS staging origin', () {
    AppConfig.setForTest(
      AppConfig(
        apiBaseUrl: 'https://dabroker-staging.duckdns.org/api/v1',
        environment: AppEnvironment.staging,
      ),
    );

    expect(
      ImageHelper.fixUrl('/storage/properties/1.jpg'),
      'https://dabroker-staging.duckdns.org/storage/properties/1.jpg',
    );
    expect(
      ImageHelper.fixUrl('http://localhost:8000/storage/properties/1.jpg'),
      'https://dabroker-staging.duckdns.org/storage/properties/1.jpg',
    );
    expect(
      ImageHelper.fixUrl('http://dabroker-staging.duckdns.org/storage/properties/1.jpg'),
      'https://dabroker-staging.duckdns.org/storage/properties/1.jpg',
    );
  });
}
