import 'dart:convert';

import 'package:broker_app/core/config/app_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAssetBundle extends CachingAssetBundle {
  _FakeAssetBundle(this.assets);

  final Map<String, String> assets;

  @override
  Future<ByteData> load(String key) async {
    final content = assets[key];
    if (content == null) {
      throw FlutterError('Asset not found: $key');
    }
    final bytes = Uint8List.fromList(utf8.encode(content));
    return ByteData.sublistView(bytes);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(AppConfig.resetForTest);

  test('loads real local, development, and staging asset configs', () async {
    await AppConfig.load(environment: AppEnvironment.local, isDebugMode: false);
    expect(AppConfig.instance.environment, AppEnvironment.local);
    expect(AppConfig.instance.apiBaseUrl, 'http://10.0.2.2:8000/api/v1');

    await AppConfig.load(
      environment: AppEnvironment.development,
      isDebugMode: false,
    );
    expect(AppConfig.instance.environment, AppEnvironment.development);
    expect(AppConfig.instance.apiBaseUrl, 'http://10.0.2.2:8000/api/v1');

    await AppConfig.load(
      environment: AppEnvironment.staging,
      isDebugMode: true,
    );
    expect(AppConfig.instance.environment, AppEnvironment.staging);
    expect(
      AppConfig.instance.apiBaseUrl,
      'https://dabroker-staging.duckdns.org/api/v1',
    );
  });

  test('staging ignores local_override.json even in debug mode', () async {
    final bundle = _FakeAssetBundle({
      'assets/config/local_override.json':
          '{"apiBaseUrl": "http://192.168.1.10:8000/api/v1"}',
      'assets/config/staging.json':
          '{"apiBaseUrl": "https://dabroker-staging.duckdns.org/api/v1/"}',
    });

    await AppConfig.load(
      environmentOverride: 'staging',
      bundle: bundle,
      isDebugMode: true,
    );

    expect(AppConfig.instance.isStaging, isTrue);
    expect(
      AppConfig.instance.apiBaseUrl,
      'https://dabroker-staging.duckdns.org/api/v1',
    );
  });

  test('production fails validation when production.json is empty and never falls back', () async {
    final bundle = _FakeAssetBundle({
      'assets/config/local_override.json':
          '{"apiBaseUrl": "http://192.168.1.10:8000/api/v1"}',
      'assets/config/staging.json':
          '{"apiBaseUrl": "https://dabroker-staging.duckdns.org/api/v1"}',
      'assets/config/production.json': '{}',
    });

    await expectLater(
      AppConfig.load(
        environmentOverride: 'production',
        bundle: bundle,
        isDebugMode: true,
      ),
      throwsStateError,
    );
  });

  test('the real production.json holds the production API address', () async {
    await AppConfig.load(
      environment: AppEnvironment.production,
      isDebugMode: false,
      isReleaseMode: true,
    );
    expect(AppConfig.instance.isProduction, isTrue);
    expect(AppConfig.instance.apiBaseUrl, 'https://api.dabroker.app/api/v1');
  });

  test('production rejects non-HTTPS URLs and accepts valid HTTPS override', () async {
    await expectLater(
      AppConfig.load(
        environmentOverride: 'production',
        apiBaseUrlOverride: 'http://api.example.com/api/v1',
      ),
      throwsStateError,
    );

    await AppConfig.load(
      environmentOverride: 'production',
      apiBaseUrlOverride: 'https://api.example.com/api/v1/',
    );
    expect(AppConfig.instance.isProduction, isTrue);
    expect(AppConfig.instance.apiBaseUrl, 'https://api.example.com/api/v1');
  });

  test('a release build never falls back to a developer address', () async {
    await expectLater(
      AppConfig.load(isDebugMode: false, isReleaseMode: true),
      throwsStateError,
    );
    await AppConfig.load(
      environmentOverride: 'staging',
      isDebugMode: false,
      isReleaseMode: true,
    );
    expect(AppConfig.instance.apiBaseUrl, startsWith('https://'));
  });

  test('rejects unsupported APP_ENV values', () async {
    await expectLater(
      AppConfig.load(environmentOverride: 'prodcution'),
      throwsStateError,
    );
  });

  test('local_override.json applies only in debug local/development builds', () async {
    final bundle = _FakeAssetBundle({
      'assets/config/local_override.json':
          '{"apiBaseUrl": "http://192.168.1.50:8000/api/v1"}',
      'assets/config/development.json':
          '{"apiBaseUrl": "http://10.0.2.2:8000/api/v1"}',
    });

    await AppConfig.load(
      environmentOverride: 'development',
      bundle: bundle,
      isDebugMode: true,
    );
    expect(AppConfig.instance.apiBaseUrl, 'http://192.168.1.50:8000/api/v1');

    await AppConfig.load(
      environmentOverride: 'development',
      bundle: bundle,
      isDebugMode: false,
    );
    expect(AppConfig.instance.apiBaseUrl, 'http://10.0.2.2:8000/api/v1');
  });
}
