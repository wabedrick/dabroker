import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geocoding/geocoding.dart';

final locationGeocoderProvider =
    Provider<Future<List<Location>> Function(String)>(
      (ref) =>
          (query) => locationFromAddress(query),
    );
