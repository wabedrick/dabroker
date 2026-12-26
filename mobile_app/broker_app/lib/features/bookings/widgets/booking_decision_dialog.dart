import 'package:broker_app/core/errors/request_failure.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/data/models/booking.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/bookings/models/booking_presentation.dart';
import 'package:broker_app/features/bookings/providers/booking_decision_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> requestBookingDecision(
  BuildContext context,
  WidgetRef ref,
  Booking booking,
  String status, {
  bool host = false,
}) async {
  String? reason;
  final requestedUser = ref.read(authStateProvider).user?.id;
  final provider = bookingDecisionProvider(booking.publicId);
  final updated = await ref.read(provider.notifier).decide(status, (
    fresh,
  ) async {
    if (!context.mounted) return false;
    final dates = BookingPresentation(fresh).dates;
    final title = switch (status) {
      'confirmed' => 'Confirm reservation?',
      'completed' => 'Complete this stay?',
      _ =>
        host && fresh.status == 'pending'
            ? 'Decline reservation?'
            : 'Cancel Booking?',
    };
    if (status == 'cancelled' && (host || fresh.status == 'confirmed')) {
      reason = await askBookingReason(
        context,
        title,
        details: _withMoney(dates, fresh),
      );
      return reason != null &&
          context.mounted &&
          ref.read(authStateProvider).user?.id == requestedUser;
    }
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => Consumer(
            builder: (context, dialogRef, _) {
              final currentUser = dialogRef.watch(
                authStateProvider.select((s) => s.user?.id),
              );
              if (currentUser != requestedUser) {
                return AlertDialog(
                  title: const Text('Account changed'),
                  content: const Text(
                    'Reopen the reservation with the correct account.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text('Close'),
                    ),
                  ],
                );
              }
              return AlertDialog(
                title: Text(title),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(fresh.lodging?.title ?? 'Accommodation reservation'),
                      const SizedBox(height: 12),
                      Text(dates),
                      const SizedBox(height: 12),
                      Text(
                        status == 'confirmed'
                            ? 'Availability will be checked again before confirming.'
                            : status == 'completed'
                            ? 'Mark this reservation completed after the stay has finished.'
                            : 'The reservation will be marked cancelled. This cannot be undone from this screen.',
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text('Keep Booking'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: Text(
                      status == 'confirmed'
                          ? 'Confirm reservation'
                          : status == 'completed'
                          ? 'Mark completed'
                          : 'Yes, Cancel',
                    ),
                  ),
                ],
              );
            },
          ),
        ) ??
        false;
  }, reason: () => reason);
  if (!context.mounted ||
      ref.read(authStateProvider).user?.id != requestedUser) {
    return;
  }
  if (updated != null) {
    ScaffoldMessenger.of(context).showAppSnackBar(
      AppSnackBar.success(content: Text('Reservation ${updated.status}.')),
    );
  } else {
    final error = ref.read(provider).error;
    if (error != null) {
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.error(
          content: Text(
            error is RequestFailure
                ? error.message
                : 'Could not update the reservation. Refresh it before retrying.',
          ),
        ),
      );
    }
  }
}

/// Cancelling a paid stay can cost money, so that is said before the reason.
String _withMoney(String dates, Booking booking) =>
    [dates, ?booking.payment?.cancelNote].join('\n\n');

Future<String?> askBookingReason(
  BuildContext context,
  String title, {
  String? details,
}) {
  final key = GlobalKey<FormFieldState<String>>();
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (details != null) Text(details),
            TextFormField(
              key: key,
              decoration: const InputDecoration(
                labelText: 'Reason',
                helperText: 'Shared with the other party',
              ),
              maxLength: 500,
              maxLines: 3,
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? 'Enter a reason' : null,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Keep Booking'),
        ),
        FilledButton(
          onPressed: () {
            if (key.currentState!.validate()) {
              Navigator.pop(context, key.currentState!.value!.trim());
            }
          },
          child: Text(title.startsWith('Decline') ? 'Decline' : 'Yes, Cancel'),
        ),
      ],
    ),
  );
}
