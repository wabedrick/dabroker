import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

class LocationState {
  final bool isLoading;
  final Position? position;
  final String? error;
  final bool isServiceDisabled;
  final bool isPermissionDenied;
  final bool isPermissionPermanentlyDenied;

  const LocationState({
    this.isLoading = false,
    this.position,
    this.error,
    this.isServiceDisabled = false,
    this.isPermissionDenied = false,
    this.isPermissionPermanentlyDenied = false,
  });

  LocationState copyWith({
    bool? isLoading,
    Position? position,
    String? error,
    bool? isServiceDisabled,
    bool? isPermissionDenied,
    bool? isPermissionPermanentlyDenied,
  }) {
    return LocationState(
      isLoading: isLoading ?? this.isLoading,
      position: position ?? this.position,
      error: error, // Nullable override
      isServiceDisabled: isServiceDisabled ?? this.isServiceDisabled,
      isPermissionDenied: isPermissionDenied ?? this.isPermissionDenied,
      isPermissionPermanentlyDenied:
          isPermissionPermanentlyDenied ?? this.isPermissionPermanentlyDenied,
    );
  }
}

class LocationProvider extends StateNotifier<LocationState> {
  LocationProvider({
    GeolocatorPlatform? platform,
    this.timeout = const Duration(seconds: 20),
  }) : _platform = platform ?? GeolocatorPlatform.instance,
       super(const LocationState());

  final GeolocatorPlatform _platform;
  final Duration timeout;
  Future<Position?>? _pending;
  int _generation = 0;

  Future<Position?> getCurrentLocation() {
    if (_pending != null) return _pending!;
    final generation = ++_generation;
    state = const LocationState(isLoading: true);
    return _pending = _request(generation).whenComplete(() {
      if (generation == _generation) _pending = null;
    });
  }

  Future<Position?> _request(int generation) async {
    LocationState result;
    try {
      result = await _locate().timeout(timeout);
    } on TimeoutException {
      result = const LocationState(
        error:
            'Finding your location took too long. Try again or search by area.',
      );
    } catch (_) {
      result = const LocationState(
        error: 'Could not get your location. Try again or search by area.',
      );
    }
    if (!mounted || generation != _generation) return null;
    state = result;
    return result.position;
  }

  bool _valid(Position position) =>
      position.latitude.isFinite &&
      position.longitude.isFinite &&
      position.latitude.abs() <= 90 &&
      position.longitude.abs() <= 180;

  Future<LocationState> _locate() async {
    if (!await _platform.isLocationServiceEnabled()) {
      return const LocationState(
        isServiceDisabled: true,
        error: 'Location services are disabled. Turn them on in Settings.',
      );
    }
    var permission = await _platform.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await _platform.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      return const LocationState(
        isPermissionPermanentlyDenied: true,
        error: 'Location access is blocked. Allow it in Settings.',
      );
    }
    if (permission == LocationPermission.denied) {
      return const LocationState(
        isPermissionDenied: true,
        error:
            'Location permission was denied. You can try again or search by area.',
      );
    }

    Position? position;
    try {
      position = await _platform.getLastKnownPosition();
    } catch (_) {
      /* Some platforms have no cached position. */
    }
    if (position != null) {
      final age = DateTime.now().difference(position.timestamp);
      if (!_valid(position) ||
          age.isNegative ||
          age > const Duration(minutes: 5)) {
        position = null;
      }
    }
    position ??= await _platform.getCurrentPosition(
      locationSettings: LocationSettings(
        accuracy: LocationAccuracy.medium,
        timeLimit: timeout,
      ),
    );
    if (!_valid(position)) {
      return const LocationState(
        error:
            'Your location could not be determined. Try again or search by area.',
      );
    }
    return LocationState(position: position);
  }

  Future<bool> openSettings() async {
    try {
      if (state.isServiceDisabled) {
        return await _platform.openLocationSettings();
      }
      if (state.isPermissionPermanentlyDenied) {
        return await _platform.openAppSettings();
      }
    } catch (_) {
      /* The header reports settings launch failures consistently. */
    }
    return false;
  }

  void clearLocation() {
    ++_generation;
    _pending = null;
    state = const LocationState();
  }
}

final locationPlatformProvider = Provider<GeolocatorPlatform>(
  (ref) => GeolocatorPlatform.instance,
);
final locationProvider = StateNotifierProvider<LocationProvider, LocationState>(
  (ref) {
    return LocationProvider(platform: ref.watch(locationPlatformProvider));
  },
);
