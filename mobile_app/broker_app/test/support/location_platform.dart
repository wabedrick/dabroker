import 'package:geolocator/geolocator.dart';

Position testPosition({
  double latitude = .3,
  double longitude = 32.5,
  DateTime? timestamp,
}) => Position(
  latitude: latitude,
  longitude: longitude,
  timestamp: timestamp ?? DateTime.now(),
  accuracy: 10,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

class TestLocationPlatform extends GeolocatorPlatform {
  bool enabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  LocationPermission requestedPermission = LocationPermission.whileInUse;
  Position? cached;
  bool cacheUnavailable = false;
  Future<Position> Function()? locate;
  int permissionRequests = 0,
      positionRequests = 0,
      appSettings = 0,
      locationSettings = 0;
  bool settingsOpen = true;
  @override
  Future<bool> isLocationServiceEnabled() async => enabled;
  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<LocationPermission> requestPermission() async {
    permissionRequests++;
    return requestedPermission;
  }

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async {
    if (cacheUnavailable) throw UnsupportedError('No cached location');
    return cached;
  }

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) {
    positionRequests++;
    return locate?.call() ?? Future.value(testPosition());
  }

  @override
  Future<bool> openAppSettings() async {
    appSettings++;
    return settingsOpen;
  }

  @override
  Future<bool> openLocationSettings() async {
    locationSettings++;
    return settingsOpen;
  }
}
