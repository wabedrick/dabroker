import '../models/admin_review.dart';

abstract interface class AdminReviewRepository {
  Future<AdminReviewPage> fetch(AdminReviewQuery query);
  Future<void> decide(
    AdminReviewItem item, {
    required bool deletion,
    required String status,
    String? reason,
    bool locationConfirmed = false,
  });
  Future<EvidenceDocument> evidence(String caseId, String documentId);
  Future<void> verifyInPerson(
    InPersonTarget target, {
    required String reason,
    bool locationConfirmed = false,
  });
}
