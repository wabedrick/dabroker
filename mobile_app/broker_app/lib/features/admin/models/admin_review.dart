import 'dart:typed_data';

typedef AdminReviewQuery = ({
  bool deletions,
  String status,
  String kind,
  int page,
  String? propertyId,
  String? lodgingId,
});

const verificationStatusFilters = [
  'pending',
  'under_review',
  'approved',
  'rejected',
  'suspended',
  'all',
];
const deletionStatusFilters = ['pending', 'approved', 'rejected', 'all'];
const verificationKindFilters = [
  'identity',
  'ownership',
  'organization',
  'authorization',
  'all',
];

/// One verification case or deletion request in a review queue.
class AdminReviewItem {
  AdminReviewItem({
    required this.id,
    required this.kind,
    required this.status,
    this.submittedBy,
    this.verificationMethod,
    this.applicantName,
    this.applicantEmail,
    this.targetLabel,
    this.requester,
    this.listingTitle,
    this.note,
    this.decisionReason,
    Iterable<String> documents = const [],
  }) : documents = List.unmodifiable(documents);

  /// Verification id, or the public id of a deletion request.
  final String id;

  /// Verification kind, or the deletion target type.
  final String kind;
  final String status;
  final int? submittedBy;
  final String? verificationMethod;
  final String? applicantName;
  final String? applicantEmail;
  final String? targetLabel;
  final String? requester;
  final String? listingTitle;
  final String? note;
  final String? decisionReason;
  final List<String> documents;

  String get statusLabel => status.replaceAll('_', ' ');
}

/// Decisions the current reviewer may offer. The server still authorizes
/// every decision; this only avoids showing controls that would be refused.
List<String> availableDecisions(
  AdminReviewItem item, {
  required bool deletions,
  required bool superAdmin,
  required int? reviewerId,
  bool allowDecisions = true,
}) {
  if (!allowDecisions) return const [];
  if (deletions) {
    return superAdmin && item.status == 'pending'
        ? const ['approved', 'rejected']
        : const [];
  }
  if (isOwnSubmission(item, reviewerId)) return const [];
  return switch (item.status) {
    'pending' => const ['under_review', 'approved', 'rejected'],
    'under_review' => const ['approved', 'rejected'],
    'approved' => const ['suspended'],
    _ => const [],
  };
}

bool isOwnSubmission(AdminReviewItem item, int? reviewerId) =>
    reviewerId != null && item.submittedBy == reviewerId;

/// Whether a decision has what the server requires before it is sent.
bool decisionReady(
  String decision,
  AdminReviewItem item, {
  required bool deletions,
  required String reason,
  required bool evidenceReviewed,
  required bool locationConfirmed,
}) {
  if ((decision == 'rejected' || decision == 'suspended') &&
      reason.trim().length < 5) {
    return false;
  }
  if (!deletions && decision == 'approved') {
    if (!evidenceReviewed) return false;
    if (item.kind == 'ownership' && !locationConfirmed) return false;
  }
  return true;
}

class OwnerReview {
  const OwnerReview({
    this.ownerId,
    required this.ownerName,
    this.ownerEmail,
    this.ownerPhone,
    this.ownerStatus,
    required this.ownerEmailVerified,
    this.propertyTitle,
    this.city,
    this.country,
    required this.ownerVerified,
    required this.canReview,
    required this.canVerifyInPerson,
    this.reviewBlocker,
  });
  final int? ownerId;
  final String ownerName;
  final String? ownerEmail;
  final String? ownerPhone;
  final String? ownerStatus;
  final bool ownerEmailVerified;
  final String? propertyTitle;
  final String? city;
  final String? country;
  final bool ownerVerified;
  final bool canReview;
  final bool canVerifyInPerson;
  final String? reviewBlocker;
}

class LodgingReview {
  LodgingReview({
    required this.hostName,
    this.hostEmail,
    required this.hostEmailVerified,
    required this.lodgingTitle,
    Iterable<String> requirements = const [],
    required this.publicationReady,
    this.identityVerified,
    this.ownershipVerified,
    required this.canVerifyInPerson,
  }) : requirements = List.unmodifiable(requirements);
  final String hostName;
  final String? hostEmail;
  final bool hostEmailVerified;
  final String lodgingTitle;
  final List<String> requirements;
  final bool publicationReady;

  /// Null when the server does not report this check.
  final bool? identityVerified;
  final bool? ownershipVerified;
  final bool canVerifyInPerson;
}

class AdminReviewPage {
  AdminReviewPage({
    required Iterable<AdminReviewItem> items,
    this.lastPage = 1,
    this.ownerReview,
    this.lodgingReview,
  }) : items = List.unmodifiable(items);
  final List<AdminReviewItem> items;
  final int lastPage;
  final OwnerReview? ownerReview;
  final LodgingReview? lodgingReview;
}

/// Private evidence downloads as octet-stream, so images are identified by
/// their file signature. Anything else is treated as a PDF to review on the
/// website.
class EvidenceDocument {
  EvidenceDocument(List<int> bytes) : bytes = Uint8List.fromList(bytes);
  final Uint8List bytes;

  bool get isImage =>
      bytes.length > 4 &&
      ((bytes[0] == 0xff && bytes[1] == 0xd8) ||
          (bytes[0] == 0x89 &&
              bytes[1] == 0x50 &&
              bytes[2] == 0x4e &&
              bytes[3] == 0x47));
}

typedef InPersonTarget = ({bool lodging, String id});

class AdminReviewFailure implements Exception {
  const AdminReviewFailure(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}
