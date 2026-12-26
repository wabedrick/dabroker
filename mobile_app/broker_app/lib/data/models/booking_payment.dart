/// Whether a booking has been paid, as the server reports it.
class BookingPayment {
  const BookingPayment({
    required this.status,
    this.canPay = false,
    this.test = false,
  });

  factory BookingPayment.fromJson(Map<String, dynamic> json) => BookingPayment(
    status: json['status'] as String? ?? 'unpaid',
    canPay: json['can_pay'] == true,
    test: json['test'] == true,
  );

  /// `unpaid`, `paid`, `partially_refunded` or `refunded`.
  final String status;

  /// Online payment is open to this account for this booking now.
  final bool canPay;

  /// The payment service is in test mode, so no real money moves.
  final bool test;

  bool get isUnpaid => status == 'unpaid';

  Map<String, dynamic> toJson() => {
    'status': status,
    'can_pay': canPay,
    'test': test,
  };

  @override
  bool operator ==(Object other) =>
      other is BookingPayment &&
      other.status == status &&
      other.canPay == canPay &&
      other.test == test;

  @override
  int get hashCode => Object.hash(status, canPay, test);
}
