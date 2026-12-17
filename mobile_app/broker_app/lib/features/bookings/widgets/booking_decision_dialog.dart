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
  });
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
