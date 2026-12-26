import 'package:flutter/foundation.dart';

/// Whether a booking has been paid and where its money is, as the server
/// reports it. The server writes the sentences, so every client shows the
/// same rules.
class BookingPayment {
  const BookingPayment({
    required this.status,
    this.canPay = false,
    this.test = false,
    this.dueAt,
    this.rules = const [],
    this.cancelNote,
    this.message,
    this.canConfirmArrival = false,
    this.canReportProblem = false,
    this.needsPayoutDetails = false,
  });

  factory BookingPayment.fromJson(Map<String, dynamic> json) => BookingPayment(
    status: json['status'] as String? ?? 'unpaid',
    canPay: json['can_pay'] == true,
    test: json['test'] == true,
    dueAt: DateTime.tryParse(json['due_at'] as String? ?? ''),
    rules: [...?(json['rules'] as List?)?.whereType<String>()],
    cancelNote: json['cancel_note'] as String?,
    message: json['message'] as String?,
    canConfirmArrival: json['can_confirm_arrival'] == true,
    canReportProblem: json['can_report_problem'] == true,
    needsPayoutDetails: json['needs_payout_details'] == true,
  );

  /// `unpaid`, `paid`, `partially_refunded` or `refunded`.
  final String status;

  /// Online payment is open to this account for this booking now.
  final bool canPay;

  /// The payment service is in test mode, so no real money moves.
  final bool test;

  /// The dates are released if the booking is still unpaid then.
  final DateTime? dueAt;

  /// The refund and payout rules of this booking. Sent to its guest only.
  final List<String> rules;

  /// What cancelling now would mean for the money already paid.
  final String? cancelNote;

  /// Where the refund (for a guest) or payout (for a host) is.
  final String? message;

  final bool canConfirmArrival, canReportProblem, needsPayoutDetails;

  bool get isUnpaid => status == 'unpaid';

  Map<String, dynamic> toJson() => {
    'status': status,
    'can_pay': canPay,
    'test': test,
    'due_at': dueAt?.toIso8601String(),
    'rules': rules,
    'cancel_note': cancelNote,
    'message': message,
    'can_confirm_arrival': canConfirmArrival,
    'can_report_problem': canReportProblem,
    'needs_payout_details': needsPayoutDetails,
  };

  @override
  bool operator ==(Object other) =>
      other is BookingPayment &&
      mapEquals(other._values, _values) &&
      listEquals(other.rules, rules);

  @override
  int get hashCode => Object.hash(status, canPay, dueAt, message, cancelNote);

  Map<String, dynamic> get _values => toJson()..remove('rules');
}
