/// What a report is about. [id] is the listing's, photo's or message's public
/// id, or the person's or review's number.
class ReportSubject {
  const ReportSubject.property(this.id) : type = 'property', label = 'property';
  const ReportSubject.lodging(this.id) : type = 'lodging', label = 'lodging';
  const ReportSubject.photo(this.id) : type = 'photo', label = 'photo';
  const ReportSubject.message(this.id) : type = 'message', label = 'message';
  ReportSubject.person(int userId)
    : type = 'user',
      id = '$userId',
      label = 'person';
  ReportSubject.review(int reviewId)
    : type = 'review',
      id = '$reviewId',
      label = 'review';

  final String type;
  final String id;

  /// Used in "Report …".
  final String label;
}

/// Why something is reported, in the order shown.
enum ReportReason {
  fraud('Fraud or scam'),
  misleading('Misleading information'),
  inappropriate('Inappropriate content'),
  spam('Spam'),
  duplicate('Duplicate listing'),
  harassment('Harassment or threats'),
  other('Something else');

  const ReportReason(this.label);

  final String label;

  /// Moderators need words when no category fits.
  bool get needsDetails => this == other;
}
