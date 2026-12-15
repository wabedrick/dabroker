import '../models/promotion.dart';

abstract interface class PromotionRepository {
  Future<PromotionCatalog> catalog(String propertyId);
  Future<PromotionPage> history(String propertyId, {required int page});
  Future<void> reserve(
    String propertyId, {
    required String key,
    DateTime? start,
  });
  Future<void> checkout(
    String propertyId, {
    required String package,
    required String key,
    DateTime? start,
  });
}
