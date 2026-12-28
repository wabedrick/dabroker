import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A place someone searched for, so lists can name it instead of showing
/// coordinates. Home and the lists share it.
class SearchedPlace {
  const SearchedPlace({required this.label, this.latitude, this.longitude});
  final String label;
  final double? latitude, longitude;
}

enum SearchedKind { properties, stays }

final searchedPlaceProvider =
    StateProvider.family<SearchedPlace?, SearchedKind>((ref, kind) => null);

extension SearchedPlaceLabel on SearchedPlace? {
  /// The name of the searched point, or '' when the list is elsewhere.
  String at(double? latitude, double? longitude) {
    final place = this;
    return place?.latitude != null &&
            place!.latitude == latitude &&
            place.longitude == longitude
        ? place.label
        : '';
  }
}
