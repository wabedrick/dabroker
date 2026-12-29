/// Something people reported, as moderators see it.
class ContentReport {
  ContentReport.fromJson(Map<String, dynamic> json)
    : id = json['public_id'] as String,
      subjectType = json['subject_type'] as String,
      reason = json['reason'] as String,
      details = json['details'] as String?,
      status = json['status'] as String,
      actionTaken = json['action_taken'] as String?,
      resolution = json['resolution'] as String?,
      title = _content(json, 'title'),
      text = _content(json, 'text'),
      imageUrl = _content(json, 'image_url'),
      reporter = json['reporter'] as String?,
      reviewer = json['reviewer'] as String?,
      createdAt = DateTime.tryParse(json['created_at'] as String? ?? ''),
      author = switch (json['author']) {
        final Map<String, dynamic> author => (
          name: author['name'] as String? ?? 'Unknown',
          status: author['status'] as String? ?? '',
          reports: (author['reports'] as num?)?.toInt() ?? 0,
        ),
        _ => null,
      };

  static String? _content(Map<String, dynamic> json, String key) {
    final content = json['content'];
    return content is Map ? content[key] as String? : null;
  }

  final String id;
  final String subjectType, reason, status;
  final String? details, actionTaken, resolution;
  final String? title, text, imageUrl, reporter, reviewer;
  final DateTime? createdAt;
  final ({String name, String status, int reports})? author;

  bool get closed => status == 'resolved' || status == 'dismissed';
}

/// What a moderator does about a report.
enum ReportDecision {
  underReview('under_review', 'none', 'Mark as being reviewed'),
  dismiss('dismissed', 'none', 'Dismiss: no rule was broken'),
  resolve('resolved', 'none', 'Resolve without removing anything'),
  remove('resolved', 'remove_content', 'Remove the content'),
  suspend('resolved', 'suspend_account', 'Suspend the account'),
  removeAndSuspend(
    'resolved',
    'remove_and_suspend',
    'Remove the content and suspend the account',
  );

  const ReportDecision(this.status, this.action, this.label);

  final String status, action, label;

  /// Closing a report needs a written reason.
  bool get closes => this != underReview;
}
