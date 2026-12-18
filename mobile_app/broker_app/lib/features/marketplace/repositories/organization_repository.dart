import '../models/organization.dart';

abstract interface class OrganizationRepository {
  Future<OrganizationPage<OrganizationSummary>> organizations({int page = 1});
  Future<void> register(String legalName);
  Future<OrganizationPage<OrganizationMember>> members(
    String organizationId, {
    int page = 1,
  });
  Future<void> addMember(String organizationId, int userId);
  Future<void> revokeMember(String organizationId, int userId);
  Future<OrganizationPage<OrganizationInvitation>> invitations({int page = 1});
  Future<void> acceptInvitation(String organizationId);
  Future<void> declineInvitation(String organizationId);
}
