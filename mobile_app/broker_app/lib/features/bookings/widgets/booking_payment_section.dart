import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/config/legal_links.dart';
import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/core/utils/device_time.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/widgets/legal_links.dart';
import 'package:broker_app/core/widgets/listing_detail_widgets.dart';
import 'package:broker_app/data/models/booking.dart';
import 'package:broker_app/features/bookings/models/booking_presentation.dart';
import 'package:broker_app/features/bookings/providers/booking_payment_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

/// Shows whether a booking is paid and what its guest or host can do about it.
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
    if (payment == null ||
        (payment.isUnpaid && !payment.canPay && payment.dueAt == null)) {
      return const SizedBox.shrink();
    }
    final provider = bookingPaymentProvider(widget.booking.publicId);
    final state = ref.watch(provider);
    final notifier = ref.read(provider.notifier);
    final price = ref.watch(bookingPresentationProvider(widget.booking)).price;
    final enabled = widget.ready && !state.busy;
    final due = payment.dueAt;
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
          if (state.error != null)
            AppNotice.error(
              message: ApiErrorHandler.getErrorMessage(state.error),
            ),
          if (!payment.isUnpaid)
            AppNotice.success(
              message: switch (payment.status) {
                'refunded' => 'This payment was refunded.',
                'partially_refunded' => 'Part of this payment was refunded.',
                _ => 'Paid. Thank you.',
              },
            )
          else if (!payment.canPay)
            AppNotice(
              message:
                  'Not paid yet. The dates are released if the guest does not pay by ${formatDeviceTime(due!)}.',
            )
          else ...[
            if (state.error == null && state.notFound)
              const AppNotice(
                message:
                    'No completed payment yet. Mobile money can take a few minutes. If you have approved it, check again before paying again.',
              ),
            if (due != null)
              AppNotice.warning(
                message:
                    'Pay by ${formatDeviceTime(due)} to keep this booking.',
              ),
            const Text(
              'Pay securely with Flutterwave by mobile money or card. DaBroker never sees your card or PIN.',
            ),
          ],
          if (payment.message case final message?) Text(message),
          if (payment.rules.isNotEmpty) _Rules(payment.rules),
          if (payment.canPay)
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
          if (payment.canPay &&
              (state.notFound || state.step == PaymentStep.waiting))
            OutlinedButton(
              onPressed: enabled ? notifier.check : null,
              child: const Text('I have paid. Check again'),
            ),
          if (payment.canConfirmArrival)
            FilledButton.icon(
              onPressed: enabled ? notifier.confirmArrival : null,
              icon: const Icon(Icons.key_outlined),
              label: const Text('I have arrived'),
            ),
          if (payment.canReportProblem)
            OutlinedButton.icon(
              onPressed: enabled ? () => _report(notifier) : null,
              icon: const Icon(Icons.report_problem_outlined),
              label: const Text('Report a problem'),
            ),
          if (payment.needsPayoutDetails)
            FilledButton.icon(
              onPressed: () => context.push(AppRoutes.payoutAccount),
              icon: const Icon(Icons.account_balance_wallet_outlined),
              label: const Text('Add payout details'),
            ),
        ],
      ),
    );
  }

  Future<void> _report(BookingPaymentNotifier notifier) async {
    final problem = await showDialog<String>(
      context: context,
      builder: (_) => const _ProblemDialog(),
    );
    if (problem == null) return;
    final sent = await notifier.reportProblem(problem);
    if (sent && mounted) {
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.success(
          content: const Text('Reported. Our team will review it.'),
        ),
      );
    }
  }
}

class _Rules extends StatelessWidget {
  const _Rules(this.rules);
  final List<String> rules;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 6,
    children: [
      Text(
        'Cancellation and refunds',
        style: Theme.of(context).textTheme.titleSmall,
      ),
      for (final rule in rules) Text('• $rule'),
      TextButton(
        onPressed: () => openLegalPage(context, LegalPage.refunds),
        child: Text(LegalPage.refunds.title),
      ),
    ],
  );
}

class _ProblemDialog extends StatefulWidget {
  const _ProblemDialog();
  @override
  State<_ProblemDialog> createState() => _ProblemDialogState();
}

class _ProblemDialogState extends State<_ProblemDialog> {
  final _field = GlobalKey<FormFieldState<String>>();

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Report a problem'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          const Text(
            'The host will not be paid until our team has reviewed this. You can report once, so include everything. The host will be told that you reported a problem.',
          ),
          TextFormField(
            key: _field,
            decoration: const InputDecoration(labelText: 'What is wrong?'),
            maxLength: 2000,
            minLines: 3,
            maxLines: 6,
            validator: (value) => (value ?? '').trim().length < 10
                ? 'Describe the problem in a sentence or more'
                : null,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
      FilledButton(
        onPressed: () {
          if (_field.currentState!.validate()) {
            Navigator.pop(context, _field.currentState!.value!.trim());
          }
        },
        child: const Text('Send report'),
      ),
    ],
  );
}
