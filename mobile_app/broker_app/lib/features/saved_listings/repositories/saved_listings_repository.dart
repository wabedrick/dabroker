import '../models/saved_listing.dart';

/// Domain-facing access to a user's saved properties and lodgings.
abstract interface class SavedListingsRepository {
  Future<SavedListingsPage> fetchPage({
    required String kind,
    required int page,
  });
  Future<void> setSaved(SavedListingKey listing, {required bool saved});
}
