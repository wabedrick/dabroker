import 'marketplace_money.dart';

class BillingPayment {
  const BillingPayment({
    required this.id,
    required this.purpose,
    required this.status,
    required this.provider,
    required this.amount,
  });

  final String id;
  final String purpose;
  final String status;
  final String provider;
  final MarketplaceMoney amount;

  bool get isDevelopmentTest =>
      provider == 'mock' ||
      provider == 'marzpay_sandbox' ||
      provider == 'flutterwave_test';
}

class BillingPage {
  BillingPage({
    required Iterable<BillingPayment> payments,
    required this.lastPage,
  }) : payments = List.unmodifiable(payments);

  final List<BillingPayment> payments;
  final int lastPage;
}

class BillingRefund {
  const BillingRefund({required this.amount, required this.reason});
  final MarketplaceMoney amount;
  final String reason;
}

class BillingReceipt {
  BillingReceipt({
    required this.payment,
    required this.refunded,
    required this.sandbox,
    required this.canCancel,
    required Iterable<BillingRefund> refunds,
  }) : refunds = List.unmodifiable(refunds);

  final BillingPayment payment;
  final MarketplaceMoney refunded;
  final bool sandbox;
  final bool canCancel;
  final List<BillingRefund> refunds;

  bool get supportsCancellation =>
      sandbox && canCancel && payment.status == 'pending';
}

/// Safe, customer-facing failure. Transport objects stay in the adapter.
class BillingFailure implements Exception {
  const BillingFailure(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}
