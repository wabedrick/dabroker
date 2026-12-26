import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/widgets/listing_detail_widgets.dart';
import 'package:broker_app/data/models/booking.dart';
import 'package:broker_app/features/bookings/models/booking_presentation.dart';
import 'package:broker_app/features/bookings/providers/booking_payment_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// Shows whether a booking is paid and lets its guest pay.
class BookingPaymentSection extends ConsumerStatefulWidget {
  const BookingPaymentSection({
    super.key,
    required this.booking,
    required this.ready,
  });
  final Booking booking;

  /// The booking is the server's current record, so it may be acted on.
  final bool ready;

  @override
  ConsumerState<BookingPaymentSection> createState() =>
      _BookingPaymentSectionState();
}

class _BookingPaymentSectionState extends ConsumerState<BookingPaymentSection> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (widget.booking.payment != null) {
          ref
              .read(bookingPaymentProvider(widget.booking.publicId).notifier)
              .returned();
        }
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final payment = widget.booking.payment;
    if (payment == null || (payment.isUnpaid && !payment.canPay)) {
      return const SizedBox.shrink();
    }
    final provider = bookingPaymentProvider(widget.booking.publicId);
    final state = ref.watch(provider);
    final notifier = ref.read(provider.notifier);
    final price = ref.watch(bookingPresentationProvider(widget.booking)).price;
    final enabled = widget.ready && !state.busy;
    return ListingDetailSection(
      title: 'Payment',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (payment.test)
            const AppNotice.warning(
              message: 'Test mode. No real money is taken.',
            ),
          if (!payment.isUnpaid)
            AppNotice.success(
              message: switch (payment.status) {
                'refunded' => 'This payment was refunded.',
                'partially_refunded' => 'Part of this payment was refunded.',
                _ => 'Paid. Thank you.',
              },
            )
          else ...[
            if (state.error != null)
              AppNotice.error(
                message: ApiErrorHandler.getErrorMessage(state.error),
              )
            else if (state.notFound)
              const AppNotice(
                message:
                    'No completed payment yet. Mobile money can take a few minutes. If you have approved it, check again before paying again.',
              ),
            const Text(
              'Pay securely with Flutterwave by mobile money or card. DaBroker never sees your card or PIN.',
            ),
            FilledButton.icon(
              onPressed: enabled
                  ? () => notifier.pay(
                      (page) =>
                          launchUrl(page, mode: LaunchMode.inAppBrowserView),
                    )
                  : null,
              icon: const Icon(Icons.lock_outline),
              label: Text(switch (state.step) {
                PaymentStep.opening => 'Opening payment…',
                PaymentStep.checking => 'Checking payment…',
                _ => 'Pay $price',
              }),
            ),
            if (state.notFound || state.step == PaymentStep.waiting)
              OutlinedButton(
                onPressed: enabled ? notifier.check : null,
                child: const Text('I have paid. Check again'),
              ),
          ],
        ],
      ),
    );
  }
}
