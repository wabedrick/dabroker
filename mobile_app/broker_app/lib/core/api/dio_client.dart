import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config/app_config.dart';

class DioClient {
  late final Dio _dio;
  late final MemCacheStore _cacheStore;
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  final Future<String?> Function()? tokenGetter;
  final VoidCallback? onSessionExpired;

  /// Asks for agreement to the terms; true once they are accepted.
  final Future<bool> Function()? onPolicyRequired;

  DioClient({
    String? cacheDir,
    this.tokenGetter,
    this.onSessionExpired,
    this.onPolicyRequired,
    String? baseUrl,
    HttpClientAdapter? httpClientAdapter,
  }) {
    _dio = Dio(
      BaseOptions(
        baseUrl: baseUrl ?? AppConfig.instance.apiBaseUrl,
        connectTimeout: const Duration(seconds: 20),
        sendTimeout: const Duration(seconds: 60),
        receiveTimeout: const Duration(seconds: 45),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

    if (httpClientAdapter != null) {
      _dio.httpClientAdapter = httpClientAdapter;
    }

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          // Booking inventory must never use a cached or offline fallback count.
          if (RegExp(
            r'/lodgings/[^/]+/availability$',
          ).hasMatch(options.uri.path)) {
            options.extra.addAll(
              const CacheOptions(
                store: null,
                policy: CachePolicy.noCache,
              ).toExtra(),
            );
          }
          // Let Dio generate the multipart boundary for FormData requests.
          if (options.data is FormData) {
            options.headers.remove('Content-Type');
          }

          // Add auth token if available
          final token = tokenGetter != null
              ? await tokenGetter!()
              : await _secureStorage.read(key: 'auth_token');
          if (token != null && token.trim().isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          return handler.next(options);
        },
        onError: (error, handler) async {
          // Handle errors globally
          if (error.response?.statusCode == 401) {
            // Token expired or invalid - clear cache and notify session expired
            await _cacheStore.clean();
            if (onSessionExpired != null) {
              onSessionExpired!.call();
            } else {
              await _secureStorage.delete(key: 'auth_token');
            }
          }
          if (_needsAgreement(error) && await onPolicyRequired!()) {
            // The refused request did nothing, so sending it again is safe.
            final request = error.requestOptions;
            final body = request.data;
            if (body is FormData) request.data = body.clone();
            request.extra[_agreedKey] = true;
            try {
              return handler.resolve(await _dio.fetch<dynamic>(request));
            } on DioException catch (second) {
              return handler.next(second);
            }
          }
          return handler.next(error);
        },
      ),
    );

    // Set up robust memory caching
    _cacheStore = MemCacheStore(
      maxSize: 10485760, // 10MB
      maxEntrySize: 1048576, // 1MB
    );

    final cacheOptions = CacheOptions(
      store: _cacheStore,
      policy: CachePolicy.request,
      hitCacheOnErrorExcept: const [
        400,
        401,
        403,
        404,
        409,
        422,
        429,
        500,
        502,
        503,
        504,
      ], // Serve cache only on offline/network errors
      maxStale: const Duration(days: 7),
      priority: CachePriority.normal,
      cipher: null,
      keyBuilder: CacheOptions.defaultCacheKeyBuilder,
      allowPostMethod: false,
    );

    _dio.interceptors.add(DioCacheInterceptor(options: cacheOptions));

    // Add logging in debug mode without headers/tokens
    if (kDebugMode) {
      _dio.interceptors.add(
        LogInterceptor(
          requestHeader: false,
          responseHeader: false,
          error: false,
        ),
      );
    }
  }

  static const _agreedKey = 'agreed_to_policies';

  /// Whether the server refused a post until the terms are accepted, and has
  /// not already been sent this request again.
  bool _needsAgreement(DioException error) =>
      onPolicyRequired != null &&
      error.response?.statusCode == 428 &&
      error.requestOptions.extra[_agreedKey] != true;

  Dio get dio => _dio;

  Future<void> clearCache() async {
    await _cacheStore.clean();
  }

  Future<void> setAuthToken(String token) async {
    await _secureStorage.write(key: 'auth_token', value: token);
  }

  Future<void> clearAuthToken() async {
    await _secureStorage.delete(key: 'auth_token');
  }

  Future<String?> getAuthToken() async {
    return await _secureStorage.read(key: 'auth_token');
  }

  Future<bool> get isAuthenticated async => (await getAuthToken()) != null;
}
