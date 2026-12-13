import 'package:broker_app/data/models/inquiry.dart';
import 'package:intl/intl.dart';

class InquiryPreview {
  InquiryPreview(this.inquiry, Map<String, dynamic> json, int? userId) {
    final messages = inquiry.messages;
    final latest = messages.isEmpty
        ? null
        : messages.reduce((a, b) => a.createdAt.isAfter(b.createdAt) ? a : b);
    counterpart = inquiry.sender?.id == userId
        ? inquiry.owner?.name ?? 'Listing contact'
        : inquiry.sender?.name ?? 'Conversation';
    final original = json['message'] as String?;
    preview =
        latest?.message ??
        (original?.isNotEmpty == true
            ? 'Initial inquiry: $original'
            : 'Open this conversation to view messages');
    final date =
        latest?.createdAt ??
        DateTime.tryParse(json['created_at']?.toString() ?? '');
    dateLabel = date == null
        ? null
        : DateFormat('MMM d, y · HH:mm').format(date.toLocal());
    final readKey = inquiry.sender?.id == userId ? 'buyer_read_at' : 'read_at';
    unread = json.containsKey(readKey) && json[readKey] == null;
  }
  final Inquiry inquiry;
  late final String counterpart, preview;
  late final String? dateLabel;
  late final bool unread;
}

class InquiryPage {
  const InquiryPage(this.items, this.page, this.lastPage);
  final List<InquiryPreview> items;
  final int page, lastPage;
}
