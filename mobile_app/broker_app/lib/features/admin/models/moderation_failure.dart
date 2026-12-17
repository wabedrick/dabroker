/// A refused moderation decision, with what the reviewer needs to act on it.
class ModerationFailure implements Exception {
  const ModerationFailure(
    this.message, {
    this.statusCode,
    this.needsVerification = false,
  });
  final String message;
  final int? statusCode;

  /// The listing cannot be approved until owner or listing verification is
  /// complete; the reviewer can open the verification review.
  final bool needsVerification;

  @override
  String toString() => message;
}
