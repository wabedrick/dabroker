import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config/app_config.dart';

class DioClient {
  late Dio _dio;
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  final Future<String?> Function()? tokenGetter;
  final VoidCallback? onSessionExpired;

  DioClient({
    String? cacheDir,
    this.tokenGetter,
    this.onSessionExpired,
  }) {
    _dio = Dio(
      BaseOptions(
        baseUrl: AppConfig.instance.apiBaseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 15),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          // Add auth token if available
          final token = tokenGetter != null
              ? await tokenGetter!()
              : await _secureStorage.read(key: 'auth_token');
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          return handler.next(options);
        },
        onError: (error, handler) async {
          // Handle errors globally
          if (error.response?.statusCode == 401) {
            // Token expired or invalid - clear token and notify session expired
            await _secureStorage.delete(key: 'auth_token');
            onSessionExpired?.call();
          }
          return handler.next(error);
        },
      ),
    );
    
    // Set up robust memory caching
    final cacheStore = MemCacheStore(
      maxSize: 10485760, // 10MB
      maxEntrySize: 1048576, // 1MB
    );

    final cacheOptions = CacheOptions(
      store: cacheStore,
      policy: CachePolicy.request, 
      hitCacheOnErrorExcept: [401, 403, 404], // Returns cache if offline
      maxStale: const Duration(days: 7),
      priority: CachePriority.normal,
      cipher: null,
      keyBuilder: CacheOptions.defaultCacheKeyBuilder,
      allowPostMethod: false,
    );

    _dio.interceptors.add(DioCacheInterceptor(options: cacheOptions));

    // Add logging in debug mode
    if (kDebugMode) {
      _dio.interceptors.add(
        LogInterceptor(requestHeader: false, responseHeader: false, error: false),
      );
    }
  }

  Dio get dio => _dio;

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
