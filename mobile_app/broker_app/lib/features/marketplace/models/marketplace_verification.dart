/// Kinds of evidence a user may submit for marketplace review.
enum VerificationKind {
  identity('identity'),
  property('property'),
  lodging('lodging'),
  organization('organization'),
  authorization('authorization');

  const VerificationKind(this.apiValue);
  final String apiValue;

  static VerificationKind parse(String value) => values.firstWhere(
    (kind) => kind.apiValue == value,
    orElse: () => throw ArgumentError.value(value, 'kind'),
  );

  /// Listing evidence follows per-country rules loaded from the server.
  bool get hasListingRequirements => this == property || this == lodging;
}

/// What a single verification request is about.
typedef VerificationTarget = ({
  VerificationKind kind,
  String? subject,
  int? employeeId,
});

class VerificationCase {
  const VerificationCase({
    this.id,
    required this.kind,
    required this.status,
    this.decisionReason,
  });
  final String? id;
  final String kind;
  final String status;
  final String? decisionReason;

  bool get awaitingReview => status == 'pending' || status == 'under_review';
  String get statusLabel => status.replaceAll('_', ' ');
}

class EvidencePolicy {
  const EvidencePolicy({required this.version, required this.retentionDays});
  final String version;
  final int retentionDays;

  @override
  bool operator ==(Object other) =>
      other is EvidencePolicy &&
      other.version == version &&
      other.retentionDays == retentionDays;
  @override
  int get hashCode => Object.hash(version, retentionDays);
}

class VerificationOverview {
  VerificationOverview({
    required Iterable<VerificationCase> cases,
    required this.ownerVerified,
    required this.emailVerified,
    this.policy,
  }) : cases = List.unmodifiable(cases);

  /// Most recent first, as returned by the server.
  final List<VerificationCase> cases;
  final bool ownerVerified;
  final bool emailVerified;
  final EvidencePolicy? policy;

  VerificationCase? get latestIdentity {
    for (final item in cases) {
      if (item.kind == 'identity') return item;
    }
    return null;
  }

  bool get ownerPending => latestIdentity?.awaitingReview ?? false;

  /// One-line status shown on the owner dashboard.
  String get ownerSummary {
    if (ownerVerified) return 'Verified owner';
    final identity = latestIdentity;
    if (identity == null) return 'Verification not submitted';
    return switch (identity.status) {
      'pending' || 'under_review' => 'Verification awaiting review',
      'rejected' => 'Verification needs attention',
      _ => 'Review your verification status',
    };
  }

  VerificationOverview copyWith({
    bool? emailVerified,
    EvidencePolicy? policy,
  }) => VerificationOverview(
    cases: cases,
    ownerVerified: ownerVerified,
    emailVerified: emailVerified ?? this.emailVerified,
    policy: policy ?? this.policy,
  );

  VerificationOverview withoutPolicy() => VerificationOverview(
    cases: cases,
    ownerVerified: ownerVerified,
    emailVerified: emailVerified,
  );
}

class EvidenceRequirements {
  EvidenceRequirements({
    required this.minimumDocuments,
    this.maximumDocuments = 4,
    Iterable<String> acceptedEvidence = const [],
    this.instructions,
  }) : acceptedEvidence = List.unmodifiable(acceptedEvidence);

  /// Identity, organization and authorization evidence need one document.
  static final general = EvidenceRequirements(minimumDocuments: 1);

  final int minimumDocuments;
  final int maximumDocuments;
  final List<String> acceptedEvidence;
  final String? instructions;
}

/// A local file chosen as evidence. Only its path and display name are kept.
class EvidenceFile {
  const EvidenceFile({required this.path, required this.name});
  final String path;
  final String name;
}

class VerificationFailure implements Exception {
  const VerificationFailure(
    this.message, {
    this.statusCode,
    this.consentExpired = false,
  });
  final String message;
  final int? statusCode;

  /// The evidence storage policy changed after the user agreed to it.
  final bool consentExpired;
  @override
  String toString() => message;
}
