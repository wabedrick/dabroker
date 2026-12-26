import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/features/bookings/providers/saved_bookings_lock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Offers the copies saved on this phone once its owner confirms who they are.
class SavedBookingsUnlock extends ConsumerWidget {
  const SavedBookingsUnlock({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lock = ref.watch(savedBookingsLockProvider);
    final noScreenLock = lock == SavedBookingsLock.noScreenLock;
    return AppNotice(
      title: 'Saved on this phone',
      message: noScreenLock
          ? 'Set a screen lock in your phone settings to see saved trips without a connection.'
          : 'Use your fingerprint, face or phone PIN to see your saved trips.',
      actionLabel: noScreenLock ? 'Try again' : 'Unlock saved trips',
      onAction: lock == SavedBookingsLock.unlocking
          ? null
          : ref.read(savedBookingsLockProvider.notifier).unlock,
    );
  }
}
