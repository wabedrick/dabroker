import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum AppEnvironment { local, development, staging, production }

class AppConfig {
  AppConfig({
    required this.apiBaseUrl,
    this.environment = AppEnvironment.development,
    this.webBaseUrl,
  });

  final String apiBaseUrl;

  /// The public website, when it has its own address. Null uses the API's.
  final String? webBaseUrl;
  final AppEnvironment environment;

  bool get isLocal => environment == AppEnvironment.local;
  bool get isDevelopment => environment == AppEnvironment.development;
  bool get isStaging => environment == AppEnvironment.staging;
  bool get isProduction => environment == AppEnvironment.production;

  static AppConfig? _instance;

  static AppConfig get instance {
    final config = _instance;
    if (config == null) {
      throw StateError('AppConfig has not been initialized');
    }
    return config;
  }

  @visibleForTesting
  static void resetForTest() {
    _instance = null;
  }

  @visibleForTesting
  static void setForTest(AppConfig config) {
    _instance = config;
  }

  static Future<void> load({
    AppEnvironment? environment,
    AssetBundle? bundle,
    bool? isDebugMode,
    bool isReleaseMode = kReleaseMode,
    String? environmentOverride,
    String? apiBaseUrlOverride,
    String? webBaseUrlOverride,
  }) async {
    final assetBundle = bundle ?? rootBundle;
    final debugMode = isDebugMode ?? kDebugMode;
    final resolvedEnvironment =
        environment ??
        _resolveEnvironment(
          environmentOverride ??
              const String.fromEnvironment('APP_ENV', defaultValue: ''),
        );

    final website =
        (webBaseUrlOverride ??
                const String.fromEnvironment('WEB_BASE_URL', defaultValue: ''))
            .trim();
    final webBaseUrl = website.isEmpty
        ? null
        : _validateAndNormalizeBaseUrl(
            website,
            resolvedEnvironment,
            source: 'WEB_BASE_URL',
            isReleaseMode: isReleaseMode,
          );

    final overrideBaseUrl =
        (apiBaseUrlOverride ??
                const String.fromEnvironment('API_BASE_URL', defaultValue: ''))
            .trim();
    if (overrideBaseUrl.isNotEmpty) {
      final normalized = _validateAndNormalizeBaseUrl(
        overrideBaseUrl,
        resolvedEnvironment,
        source: 'API_BASE_URL',
        isReleaseMode: isReleaseMode,
      );
      _instance = AppConfig(
        apiBaseUrl: normalized,
        environment: resolvedEnvironment,
        webBaseUrl: webBaseUrl,
      );
      return;
    }

    if (debugMode &&
        (resolvedEnvironment == AppEnvironment.local ||
            resolvedEnvironment == AppEnvironment.development)) {
      final localOverride = await _loadLocalOverride(assetBundle);
      if (localOverride != null) {
        final normalized = _validateAndNormalizeBaseUrl(
          localOverride,
          resolvedEnvironment,
          source: 'assets/config/local_override.json',
          isReleaseMode: isReleaseMode,
        );
        _instance = AppConfig(
          apiBaseUrl: normalized,
          environment: resolvedEnvironment,
          webBaseUrl: webBaseUrl,
        );
        return;
      }
    }

    final assetPath = 'assets/config/${resolvedEnvironment.name}.json';
    final raw = await assetBundle.loadString(assetPath);
    final decoded = json.decode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw StateError('Invalid JSON object in $assetPath');
    }

    final baseUrl = (decoded['apiBaseUrl'] as String?)?.trim();
    if (baseUrl == null || baseUrl.isEmpty) {
      throw StateError(
        'Missing or empty "apiBaseUrl" for ${resolvedEnvironment.name} in '
        '$assetPath. Configure $assetPath or pass --dart-define=API_BASE_URL=...',
      );
    }

    final normalized = _validateAndNormalizeBaseUrl(
      baseUrl,
      resolvedEnvironment,
      source: assetPath,
      isReleaseMode: isReleaseMode,
    );

    _instance = AppConfig(
      apiBaseUrl: normalized,
      environment: resolvedEnvironment,
      webBaseUrl: webBaseUrl,
    );
  }

  static Future<String?> _loadLocalOverride(AssetBundle assetBundle) async {
    const assetPath = 'assets/config/local_override.json';
    try {
      final raw = await assetBundle.loadString(assetPath);
      final map = json.decode(raw) as Map<String, dynamic>;
      final baseUrl = (map['apiBaseUrl'] as String?)?.trim();
      if (baseUrl == null || baseUrl.isEmpty) {
        return null;
      }

      return baseUrl;
    } catch (_) {
      return null;
    }
  }

  static AppEnvironment _resolveEnvironment(String rawEnvValue) {
    final normalized = rawEnvValue.trim().toLowerCase();
    if (normalized.isEmpty) {
      return AppEnvironment.development;
    }

    switch (normalized) {
      case 'local':
        return AppEnvironment.local;
      case 'development':
      case 'dev':
        return AppEnvironment.development;
      case 'staging':
      case 'stage':
        return AppEnvironment.staging;
      case 'production':
      case 'prod':
        return AppEnvironment.production;
      default:
        throw StateError(
          'Unsupported APP_ENV "$rawEnvValue". '
          'Expected local, development, staging, or production.',
        );
    }
  }

  static String _validateAndNormalizeBaseUrl(
    String rawUrl,
    AppEnvironment environment, {
    required String source,
    required bool isReleaseMode,
  }) {
    final trimmed = rawUrl.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw StateError(
        'Invalid address ($rawUrl) in $source for ${environment.name}.',
      );
    }

    if ((environment == AppEnvironment.staging ||
            environment == AppEnvironment.production) &&
        uri.scheme != 'https') {
      throw StateError(
        'Environment ${environment.name} requires an HTTPS "apiBaseUrl" in $source.',
      );
    }

    // A build for people to install must never fall back to a developer's computer.
    if (isReleaseMode && uri.scheme != 'https') {
      throw StateError(
        'Release builds require an HTTPS "apiBaseUrl". Build with '
        '--dart-define=APP_ENV=production or --dart-define=APP_ENV=staging.',
      );
    }

    return trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
  }
}
