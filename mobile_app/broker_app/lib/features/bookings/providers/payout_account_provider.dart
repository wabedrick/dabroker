import 'package:broker_app/data/models/payout_account.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/bookings/providers/booking_decision_provider.dart';
import 'package:broker_app/features/bookings/providers/booking_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where the signed-in host is paid, or null when not added yet.
final payoutAccountProvider =
    AsyncNotifierProvider.autoDispose<PayoutAccountNotifier, PayoutAccount?>(
      PayoutAccountNotifier.new,
    );

class PayoutAccountNotifier extends AutoDisposeAsyncNotifier<PayoutAccount?> {
  @override
  Future<PayoutAccount?> build() {
    ref.watch(authStateProvider.select((s) => s.user?.id));
    return ref.watch(bookingRepositoryProvider).getPayoutAccount();
  }

  /// Throws when the server refuses, so the form can keep what was typed.
  Future<void> save(PayoutAccount account) async {
    final saved = await ref
        .read(bookingRepositoryProvider)
        .savePayoutAccount(account);
    state = AsyncData(saved);
    // Bookings on screen may be asking for these details.
    ref.invalidate(bookingRecordProvider);
  }
}
