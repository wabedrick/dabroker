import 'dart:async';
import 'package:broker_app/core/providers/location_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import '../../support/location_platform.dart';

void main() {
  late TestLocationPlatform platform;
  late LocationProvider provider;
  late ProviderContainer container;
  setUp(() {
    platform = TestLocationPlatform();
    container = ProviderContainer(
      overrides: [
        locationProvider.overrideWith(
          (ref) => LocationProvider(
            platform: platform,
            timeout: const Duration(milliseconds: 30),
          ),
        ),
      ],
    );
    provider = container.read(locationProvider.notifier);
  });
  tearDown(() => container.dispose());

  test(
    'services off and permanently denied open the correct settings',
    () async {
      platform.enabled = false;
      expect(await provider.getCurrentLocation(), isNull);
      expect(container.read(locationProvider).isServiceDisabled, isTrue);
      expect(container.read(locationProvider).isLoading, isFalse);
      expect(await provider.openSettings(), isTrue);
      expect(platform.locationSettings, 1);
      platform.enabled = true;
      platform.permission = LocationPermission.denied;
      platform.requestedPermission = LocationPermission.deniedForever;
      expect(await provider.getCurrentLocation(), isNull);
      expect(
        container.read(locationProvider).isPermissionPermanentlyDenied,
        isTrue,
      );
      expect(platform.permissionRequests, 1);
      await provider.openSettings();
      expect(platform.appSettings, 1);
      expect(platform.positionRequests, 0);
    },
  );
  test(
    'ordinary denial is retryable and leaves no stale error or position',
    () async {
      platform.permission = LocationPermission.denied;
      platform.requestedPermission = LocationPermission.denied;
      expect(await provider.getCurrentLocation(), isNull);
      expect(container.read(locationProvider).isPermissionDenied, isTrue);
      platform.requestedPermission = LocationPermission.whileInUse;
      expect(await provider.getCurrentLocation(), isNotNull);
      expect(container.read(locationProvider).error, isNull);
      expect(container.read(locationProvider).isPermissionDenied, isFalse);
    },
  );
  test(
    'fresh cache is reused; stale and invalid cache use current GPS',
    () async {
      platform.cached = testPosition(
        timestamp: DateTime.now().subtract(const Duration(minutes: 2)),
      );
      expect(await provider.getCurrentLocation(), platform.cached);
      expect(platform.positionRequests, 0);
      platform.cached = testPosition(
        timestamp: DateTime.now().subtract(
          const Duration(minutes: 5, seconds: 1),
        ),
      );
      await provider.getCurrentLocation();
      platform.cached = testPosition(latitude: double.nan);
      await provider.getCurrentLocation();
      platform.cached = testPosition(
        timestamp: DateTime.now().add(const Duration(minutes: 2)),
      );
      await provider.getCurrentLocation();
      expect(platform.positionRequests, 3);
    },
  );
  test(
    'missing cache support falls back to GPS and invalid GPS is rejected',
    () async {
      platform.cacheUnavailable = true;
      expect(await provider.getCurrentLocation(), isNotNull);
      platform.locate = () async => testPosition(latitude: 91);
      expect(await provider.getCurrentLocation(), isNull);
      expect(container.read(locationProvider).position, isNull);
      expect(container.read(locationProvider).isLoading, isFalse);
    },
  );
  test(
    'simultaneous requests share a lookup and timeout allows a retry',
    () async {
      final pending = Completer<Position>();
      platform.locate = () => pending.future;
      final first = provider.getCurrentLocation();
      final second = provider.getCurrentLocation();
      expect(identical(first, second), isTrue);
      expect(await first, isNull);
      expect(platform.positionRequests, 1);
      expect(container.read(locationProvider).error, contains('too long'));
      expect(container.read(locationProvider).isLoading, isFalse);
      platform.locate = () async => testPosition(latitude: 1);
      expect((await provider.getCurrentLocation())!.latitude, 1);
      pending.complete(testPosition(latitude: 2));
      await Future<void>.delayed(Duration.zero);
      expect(container.read(locationProvider).position!.latitude, 1);
    },
  );
  test('clear cancels state updates from an older lookup', () async {
    final pending = Completer<Position>();
    platform.locate = () => pending.future;
    final request = provider.getCurrentLocation();
    provider.clearLocation();
    pending.complete(testPosition());
    expect(await request, isNull);
    expect(container.read(locationProvider).position, isNull);
    expect(container.read(locationProvider).isLoading, isFalse);
  });
}
