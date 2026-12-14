import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/property.dart';

typedef SavedListingKey = ({String kind, String id});

sealed class SavedListing {
  const SavedListing();
  String get id;
}

final class SavedProperty extends SavedListing {
  const SavedProperty(this.property);
  final Property property;
  @override
  String get id => property.id;
}

final class SavedLodging extends SavedListing {
  const SavedLodging(this.lodging);
  final Lodging lodging;
  @override
  String get id => lodging.id;
}

class SavedListingsPage {
  SavedListingsPage({required List<SavedListing> items, required this.lastPage})
    : items = List.unmodifiable(items);
  final List<SavedListing> items;
  final int lastPage;
}
