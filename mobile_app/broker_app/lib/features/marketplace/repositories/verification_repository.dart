import '../models/marketplace_verification.dart';

abstract interface class VerificationRepository {
  Future<VerificationOverview> overview();
  Future<EvidenceRequirements> requirements(
    VerificationKind kind,
    String subject,
  );
  Future<void> sendEmailCode();
  Future<void> verifyEmail(String code);
  Future<void> submit(
    VerificationTarget target, {
    required String consentVersion,
    required List<EvidenceFile> documents,
  });
}
