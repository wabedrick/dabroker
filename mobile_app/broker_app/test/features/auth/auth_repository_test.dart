import 'dart:convert';

import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/auth/auth_repository.dart';
import 'package:broker_app/core/storage/storage_service.dart';
import 'package:dio/dio.dart';
import 'package:broker_app/core/errors/request_failure.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Storage extends Mock implements StorageService {}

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

Matcher isFailure(String message) =>
    isA<RequestFailure>().having((f) => f.message, 'message', message);

void main() {
  late _Storage storage;

  setUp(() {
    storage = _Storage();
    when(() => storage.getAuthToken()).thenAnswer((_) async => null);
    when(() => storage.saveAuthToken(any())).thenAnswer((_) async {});
    when(() => storage.saveUser(any())).thenAnswer((_) async {});
    when(() => storage.getTrustedDeviceToken()).thenAnswer((_) async => null);
    when(() => storage.saveTrustedDeviceToken(any())).thenAnswer((_) async {});
    when(() => storage.clearAuthToken()).thenAnswer((_) async {});
    when(() => storage.clearUser()).thenAnswer((_) async {});
    when(() => storage.isLoggedIn).thenAnswer((_) async => false);
  });

  DioClient makeClient(
    Future<ResponseBody> Function(RequestOptions options) handler,
  ) {
    return DioClient(
      baseUrl: 'https://dabroker-staging.duckdns.org/api/v1',
      tokenGetter: () => storage.getAuthToken(),
      onSessionExpired: () {
        storage.clearAuthToken();
        storage.clearUser();
      },
      httpClientAdapter: _StubAdapter(handler),
    );
  }

  ResponseBody jsonResponse(Object body, int status) {
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  test('a trusted device is saved and offered at the next sign-in', () async {
    final sent = <Map<String, dynamic>>[];
    final repo = AuthRepository(
      makeClient((options) async {
        sent.add(Map<String, dynamic>.from(options.data as Map));
        return jsonResponse({
          'message': 'Login successful.',
          'data': {
            'token': 'session',
            if (sent.length == 1) 'trusted_device_token': 'device-secret',
            'user': {
              'id': 1,
              'name': 'Ada Admin',
              'email': 'admin@example.com',
              'preferred_role': 'admin',
              'status': 'active',
              'roles': ['admin'],
              'permissions': [],
              'created_at': '2026-12-09T00:00:00Z',
              'updated_at': '2026-12-09T00:00:00Z',
            },
          },
        }, 200);
      }),
      storage,
    );
    Future<void> signIn({String? code, bool trust = false}) => repo.login(
      identifier: 'admin@example.com',
      password: 'secret-pass',
      code: code,
      trustDevice: trust,
    );

    await signIn(code: '123456', trust: true);
    expect(sent.last['trust_device'], isTrue);
    expect(sent.last.containsKey('trusted_device_token'), isFalse);
    verify(() => storage.saveTrustedDeviceToken('device-secret')).called(1);

    when(
      () => storage.getTrustedDeviceToken(),
    ).thenAnswer((_) async => 'device-secret');
    await signIn();
    expect(sent.last['trusted_device_token'], 'device-secret');
    expect(sent.last.containsKey('trust_device'), isFalse);
    verifyNever(() => storage.saveTrustedDeviceToken(any()));
  });

  test(
    'register sends required email, trims fields, and parses pending user response',
    () async {
      Map<String, dynamic>? sentBody;
      final repo = AuthRepository(
        makeClient((options) async {
          sentBody = Map<String, dynamic>.from(options.data as Map);
          return jsonResponse({
            'message':
                'Registration successful. Verify the OTP to activate your account.',
            'data': {
              'id': 42,
              'name': 'Alice Host',
              'email': 'alice@example.com',
              'phone': '+256700000123',
              'country_code': '+256',
              'preferred_role': 'host',
              'status': 'pending',
              'roles': ['buyer', 'host'],
              'permissions': [],
              'created_at': '2026-12-09T00:00:00Z',
              'updated_at': '2026-12-09T00:00:00Z',
            },
          }, 201);
        }),
        storage,
      );

      final res = await repo.register(
        name: '  Alice Host  ',
        email: ' alice@example.com ',
        phone: '+256700000123',
        countryCode: '+256',
        password: 'SuperSecure#123',
        passwordConfirmation: 'SuperSecure#123',
        preferredRole: 'host',
      );

      expect(sentBody?['email'], 'alice@example.com');
      expect(sentBody?['name'], 'Alice Host');
      expect(sentBody?['preferred_role'], 'host');
      expect(res.data.id, 42);
      expect(res.data.status, 'pending');
      expect(res.data.preferredRole, 'host');
    },
  );

  test(
    'duplicate email without phone surfaces the email validation error',
    () async {
      Map<String, dynamic>? sentBody;
      final repo = AuthRepository(
        makeClient((options) async {
          sentBody = Map<String, dynamic>.from(options.data as Map);
          return jsonResponse({
            'message': 'The email has already been taken.',
            'errors': {
              'email': ['The email has already been taken.'],
            },
          }, 422);
        }),
        storage,
      );

      await expectLater(
        repo.register(
          name: 'Alice',
          email: 'taken@example.com',
          password: 'SuperSecure#123',
          passwordConfirmation: 'SuperSecure#123',
        ),
        throwsA(
          isFailure(
            'This email is already registered. Sign in or reset your password.',
          ),
        ),
      );

      expect(sentBody?['email'], 'taken@example.com');
      expect(sentBody?.containsKey('phone'), isFalse);
      expect(sentBody?.containsKey('country_code'), isFalse);
      verifyNever(() => storage.saveAuthToken(any()));
    },
  );

  test(
    'register surfaces Laravel 422 validation errors and 500 server errors',
    () async {
      final repo422 = AuthRepository(
        makeClient(
          (_) async => jsonResponse({
            'message': 'The phone has already been taken.',
            'errors': {
              'phone': ['The phone has already been taken.'],
            },
          }, 422),
        ),
        storage,
      );

      await expectLater(
        repo422.register(
          name: 'Alice',
          email: 'a@example.com',
          phone: '+256700000123',
          countryCode: '+256',
          password: 'SuperSecure#123',
          passwordConfirmation: 'SuperSecure#123',
        ),
        throwsA(isFailure('The phone has already been taken.')),
      );

      final repo500 = AuthRepository(
        makeClient((_) async => jsonResponse({'message': 'Server Error'}, 500)),
        storage,
      );

      await expectLater(
        repo500.register(
          name: 'Alice',
          email: 'a@example.com',
          phone: '+256700000123',
          countryCode: '+256',
          password: 'SuperSecure#123',
          passwordConfirmation: 'SuperSecure#123',
        ),
        throwsA(
          isFailure(
            'The server is temporarily unavailable. Please try again shortly.',
          ),
        ),
      );
    },
  );

  test(
    'login stores Sanctum token and logout clears token, user, and cache',
    () async {
      var loggedOutOnServer = false;
      when(() => storage.isLoggedIn).thenAnswer((_) async => true);

      final repo = AuthRepository(
        makeClient((options) async {
          if (options.path == '/auth/login') {
            return jsonResponse({
              'message': 'Login successful.',
              'data': {
                'token': 'sanctum|test-token',
                'user': {
                  'id': 42,
                  'name': 'Alice Host',
                  'email': 'alice@example.com',
                  'phone': '+256700000123',
                  'country_code': '+256',
                  'preferred_role': 'host',
                  'status': 'active',
                  'roles': ['buyer', 'host'],
                  'permissions': [],
                  'created_at': '2026-12-09T00:00:00Z',
                  'updated_at': '2026-12-09T00:00:00Z',
                },
              },
            }, 200);
          }
          if (options.path == '/auth/logout') {
            loggedOutOnServer = true;
            return jsonResponse({'message': 'Logged out successfully.'}, 200);
          }
          return jsonResponse({}, 404);
        }),
        storage,
      );

      final loginRes = await repo.login(
        identifier: ' alice@example.com ',
        password: 'SuperSecure#123',
      );
      expect(loginRes.token, 'sanctum|test-token');
      verify(() => storage.saveAuthToken('sanctum|test-token')).called(1);
      verify(() => storage.saveUser(any())).called(1);

      await repo.logout();
      expect(loggedOutOnServer, isTrue);
      verify(() => storage.clearAuthToken()).called(1);
      verify(() => storage.clearUser()).called(1);
    },
  );
}
