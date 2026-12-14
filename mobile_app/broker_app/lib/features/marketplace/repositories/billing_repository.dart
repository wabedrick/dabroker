import '../models/billing.dart';

abstract interface class BillingRepository {
  Future<BillingPage> history({required int page});
  Future<BillingReceipt> receipt(String id);
  Future<void> cancel(String id);
}
