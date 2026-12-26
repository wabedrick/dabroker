import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/bookings/providers/booking_decision_provider.dart';
import 'package:broker_app/features/bookings/providers/booking_provider.dart';
import 'package:broker_app/features/bookings/repositories/booking_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum PaymentStep { idle, opening, waiting, checking, sending }

class BookingPaymentState {
  const BookingPaymentState({
    this.step = PaymentStep.idle,
    this.error,
    this.notFound = false,
  });
  final PaymentStep step;
  final Object? error;

  /// The person came back, but the provider reports no completed payment.
  final bool notFound;

  bool get busy => const [
    PaymentStep.opening,
    PaymentStep.checking,
    PaymentStep.sending,
  ].contains(step);
}

final bookingPaymentProvider = StateNotifierProvider.autoDispose
    .family<BookingPaymentNotifier, BookingPaymentState, String>((ref, id) {
      ref.watch(authStateProvider.select((s) => s.user?.id));
      return BookingPaymentNotifier(
        ref.watch(bookingRepositoryProvider),
        id,
        onChanged: () => ref.invalidate(bookingRecordProvider(id)),
      );
    });

class BookingPaymentNotifier extends StateNotifier<BookingPaymentState> {
  BookingPaymentNotifier(this.repository, this.id, {this.onChanged})
    : super(const BookingPaymentState());
  final BookingRepository repository;
  final String id;
  final void Function()? onChanged;

  /// Shows the payment page with [show], then waits for the person to return.
  Future<void> pay(Future<bool> Function(Uri page) show) async {
    if (!mounted || state.busy) return;
    state = const BookingPaymentState(step: PaymentStep.opening);
    try {
      final page = (await repository.openPayment(id)).page;
      if (!mounted) return;
      if (page == null) {
        state = const BookingPaymentState();
        onChanged?.call();
        return;
      }
      state = const BookingPaymentState(step: PaymentStep.waiting);
      if (!await show(page)) {
        throw StateError('No browser is available to open the payment page.');
      }
    } catch (error) {
      if (mounted) state = BookingPaymentState(error: error);
    }
  }

  /// Checks the outcome. Closing the payment page proves nothing by itself.
  Future<void> check() async {
    if (!mounted || state.busy) return;
    state = const BookingPaymentState(step: PaymentStep.checking);
    try {
      final payment = await repository.verifyPayment(id);
      if (!mounted) return;
      state = BookingPaymentState(notFound: payment.isUnpaid);
      if (!payment.isUnpaid) onChanged?.call();
    } catch (error) {
      if (mounted) state = BookingPaymentState(error: error, notFound: true);
    }
  }

  Future<bool> confirmArrival() => _send(() => repository.confirmArrival(id));

  Future<bool> reportProblem(String problem) =>
      _send(() => repository.reportProblem(id, problem));

  Future<bool> _send(Future<void> Function() request) async {
    if (!mounted || state.busy) return false;
    state = const BookingPaymentState(step: PaymentStep.sending);
    try {
      await request();
      if (!mounted) return false;
      state = const BookingPaymentState();
      onChanged?.call();
      return true;
    } catch (error) {
      if (mounted) state = BookingPaymentState(error: error);
      return false;
    }
  }

  /// Checks only when a payment page was opened from here.
  Future<void> returned() async {
    if (state.step == PaymentStep.waiting) await check();
  }
}
