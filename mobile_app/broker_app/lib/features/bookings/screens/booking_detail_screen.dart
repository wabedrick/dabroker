import 'package:go_router/go_router.dart';
import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/errors/request_failure.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/features/bookings/models/booking_presentation.dart';
import 'package:broker_app/core/utils/device_time.dart';
import 'package:broker_app/core/utils/status_badge.dart';
import 'package:broker_app/core/widgets/booking_timeline.dart';
import 'package:broker_app/core/widgets/listing_detail_widgets.dart';
import 'package:broker_app/data/models/booking.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/bookings/providers/booking_decision_provider.dart';
import 'package:broker_app/features/bookings/providers/saved_bookings_lock.dart';
import 'package:broker_app/features/bookings/widgets/saved_bookings_unlock.dart';
import 'package:broker_app/core/widgets/marketplace_status_view.dart';
import 'package:broker_app/features/bookings/widgets/booking_decision_dialog.dart';
import 'package:broker_app/features/bookings/widgets/booking_payment_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

class BookingDetailScreen extends ConsumerWidget {
  const BookingDetailScreen({
    super.key,
    required this.booking,
    this.isHost = false,
  });
  final Booking booking;
  final bool isHost;

  Future<void> _contact(
    BuildContext context,
    Booking current,
    bool hostView,
  ) async {
    final name = hostView ? current.user?.name : current.lodging?.host?.name;
    final email = hostView ? current.user?.email?.trim() : null;
    final router = GoRouter.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Contact ${name?.isNotEmpty == true
                      ? name
                      : hostView
                      ? 'guest'
                      : 'host'}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                ListTile(
                  leading: const Icon(Icons.chat_bubble_outline),
                  title: const Text('Chat in App'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    router.push(
                      AppRoutes.bookingChat(
                        current.publicId,
                        title: name?.isNotEmpty == true
                            ? name!
                            : 'Booking conversation',
                      ),
                    );
                  },
                ),
                if (email?.isNotEmpty == true)
                  ListTile(
                    leading: const Icon(Icons.email_outlined),
                    title: Text(email!),
                    onTap: () async {
                      Navigator.pop(sheetContext);
                      try {
                        final opened = await launchUrl(
                          Uri(
                            scheme: 'mailto',
                            path: email,
                            query:
                                'subject=${Uri.encodeComponent('DaBroker booking ${current.publicId}')}',
                          ),
                        );
                        if (!opened) throw StateError('Email app unavailable');
                      } catch (_) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showAppSnackBar(
                            AppSnackBar.warning(
                              content: const Text(
                                'Could not open an email app. Please use Chat in App.',
                              ),
                            ),
                          );
                        }
                      }
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(authStateProvider.select((s) => s.user?.id));
    final participant =
        userId != null &&
        (booking.userId == userId ||
            booking.lodging?.hostId == userId ||
            booking.lodging?.host?.id == userId);
    if (!participant) {
      return Scaffold(
        appBar: AppBar(title: const Text('Booking Details')),
        body: const Center(
          child: Text('Sign in with the account for this reservation.'),
        ),
      );
    }
    final record = ref.watch(bookingRecordProvider(booking.publicId));
    final current = record.valueOrNull ?? booking;
    final savedAt = ref
        .watch(savedBookingProvider(booking.publicId))
        .valueOrNull
        ?.savedAt;
    final decision = ref.watch(bookingDecisionProvider(booking.publicId));
    final hostView = isHost && current.lodging?.hostId == userId;
    final guestView = current.userId == userId && !hostView;
    final ready =
        record.hasValue &&
        !record.isLoading &&
        !record.hasError &&
        !decision.isLoading;
    final colors = Theme.of(context).colorScheme;
    final badge = bookingStatusBadgeColors(colors, current.status);
    final name = (hostView ? current.user?.name : current.lodging?.host?.name)
        ?.trim();
    final presentation = ref.watch(bookingPresentationProvider(current));
    final nights = presentation.nights;
    final guidance = switch (current.status) {
      'pending' =>
        hostView
            ? 'Review this request and confirm only when you can accommodate the guest.'
            : 'Your request is awaiting the host’s confirmation.',
      'confirmed' =>
        'Your reservation is confirmed. Use the conversation to coordinate arrival.',
      'completed' => 'This reservation has been marked completed.',
      _ => 'Review the latest reservation details below.',
    };
    return Scaffold(
      appBar: AppBar(
        title: const Text('Booking Details'),
        actions: [
          IconButton(
            tooltip: 'Refresh reservation',
            onPressed: decision.isLoading || record.isLoading
                ? null
                : () => ref.invalidate(bookingRecordProvider(booking.publicId)),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          if (decision.isLoading) return;
          try {
            await ref
                .refresh(bookingRecordProvider(booking.publicId).future)
                .then<void>((_) {});
          } catch (_) {
            /* The inline retry remains available. */
          }
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (record.isLoading) const LinearProgressIndicator(),
              if (record.hasError)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        savedAt == null
                            ? 'Could not refresh this reservation. Saved details are shown; actions require a current record.'
                            : 'Could not refresh this reservation. These details were saved on ${formatDeviceTime(savedAt)} and may have changed; actions require a current record.',
                      ),
                      TextButton(
                        onPressed: () => ref.invalidate(
                          bookingRecordProvider(booking.publicId),
                        ),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              if (current.status == 'cancelled')
                _CancelledStay(reason: current.cancellationReason)
              else ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: badge.background,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: badge.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        current.status.toUpperCase(),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: badge.foreground,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(guidance),
                    ],
                  ),
                ),
                BookingTimeline(status: current.status),
              ],
              ListingDetailSection(
                title: 'Your stay',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      current.lodging?.title ?? 'Accommodation booking',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    if (current.lodging?.address?.isNotEmpty == true)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(current.lodging!.address!),
                      ),
                    if (current.lodgingRoom != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text('Room: ${current.lodgingRoom!.name}'),
                      ),
                  ],
                ),
              ),
              ListingDetailSection(
                title: 'Reservation details',
                child: ListingDetailFacts(
                  facts: [
                    (label: 'Check-in', value: presentation.checkIn),
                    (label: 'Check-out', value: presentation.checkOut),
                    if (nights > 0)
                      (
                        label: 'Length of stay',
                        value: '$nights ${nights == 1 ? 'night' : 'nights'}',
                      ),
                    (label: 'Guests', value: '${current.guestsCount}'),
                    (
                      label: 'Rooms',
                      value: current.roomsCount?.toString() ?? 'Not recorded',
                    ),
                  ],
                ),
              ),
              ListingDetailSection(
                title: hostView ? 'Guest' : 'Host',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    child: Text(
                      name?.isNotEmpty == true
                          ? name!.characters.first.toUpperCase()
                          : '?',
                    ),
                  ),
                  title: Text(
                    name?.isNotEmpty == true
                        ? name!
                        : hostView
                        ? 'Guest'
                        : 'Host',
                  ),
                  trailing: IconButton(
                    tooltip: 'Contact ${hostView ? 'guest' : 'host'}',
                    icon: const Icon(Icons.chat_bubble_outline),
                    onPressed: ready
                        ? () => _contact(context, current, hostView)
                        : null,
                  ),
                ),
              ),
              if (current.notes?.isNotEmpty == true)
                ListingDetailSection(
                  title: 'Booking notes',
                  child: Text(current.notes!),
                ),
              ListingDetailSection(
                title: 'Room subtotal · excluding taxes',
                child: ListingDetailFacts(
                  facts: [
                    (
                      label: 'Amount recorded for this booking',
                      value: presentation.price,
                    ),
                  ],
                ),
              ),
              BookingPaymentSection(booking: current, ready: ready),
              SelectableText(
                'Booking Reference: ${current.publicId}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (current.createdAt != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('Booked on ${presentation.created}'),
                ),
              const SizedBox(height: 24),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  if (hostView && current.status == 'pending') ...[
                    OutlinedButton(
                      onPressed: ready
                          ? () => requestBookingDecision(
                              context,
                              ref,
                              current,
                              'cancelled',
                              host: true,
                            )
                          : null,
                      child: const Text('Reject Booking'),
                    ),
                    FilledButton(
                      onPressed: ready
                          ? () => requestBookingDecision(
                              context,
                              ref,
                              current,
                              'confirmed',
                              host: true,
                            )
                          : null,
                      child: const Text('Confirm Booking'),
                    ),
                  ],
                  if (hostView && current.status == 'confirmed') ...[
                    FilledButton(
                      onPressed: ready
                          ? () => requestBookingDecision(
                              context,
                              ref,
                              current,
                              'completed',
                              host: true,
                            )
                          : null,
                      child: const Text('Mark completed'),
                    ),
                    OutlinedButton(
                      onPressed: ready
                          ? () => requestBookingDecision(
                              context,
                              ref,
                              current,
                              'cancelled',
                              host: true,
                            )
                          : null,
                      child: const Text('Cancel reservation'),
                    ),
                  ],
                  if (guestView &&
                      ['pending', 'confirmed'].contains(current.status))
                    OutlinedButton.icon(
                      onPressed: ready
                          ? () => requestBookingDecision(
                              context,
                              ref,
                              current,
                              'cancelled',
                            )
                          : null,
                      icon: const Icon(Icons.cancel_outlined),
                      label: const Text('Cancel Booking'),
                    ),
                ],
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class _CancelledStay extends StatelessWidget {
  const _CancelledStay({this.reason});
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final explanation = reason?.trim() ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          colors.error.withValues(alpha: .055),
          colors.surface,
        ),
        border: Border.all(color: colors.error.withValues(alpha: .20)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: colors.errorContainer,
                foregroundColor: colors.onErrorContainer,
                child: const Icon(Icons.event_busy_rounded),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'CANCELLED',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                    color: colors.error,
                  ),
                ),
              ),
            ],
          ),
          if (explanation.isNotEmpty) ...[
            Divider(height: 28, color: colors.error.withValues(alpha: .18)),
            Text(
              'Reason',
              style: theme.textTheme.labelLarge?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(explanation, style: theme.textTheme.bodyLarge),
          ],
        ],
      ),
    );
  }
}

/// Opens a booking from its id (links, notifications). [initial] shows at
/// once while the latest copy loads. The viewer is the host when the booking
/// is not their own.
class BookingDetailLoader extends ConsumerWidget {
  const BookingDetailLoader({super.key, required this.bookingId, this.initial});
  final String bookingId;
  final Booking? initial;

  String _failureMessage(Object? error) {
    if (error is! RequestFailure) return 'Please try again.';
    return switch (error.statusCode ?? 0) {
      401 => 'Please sign in again to view this booking.',
      403 => 'Sign in with the guest or host account for this booking.',
      404 => 'This booking is no longer available.',
      >= 500 =>
        'The server could not load this booking (HTTP ${error.statusCode}). Please try again shortly.',
      _ => error.message,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(authStateProvider.select((s) => s.user?.id));
    final result = ref.watch(bookingRecordProvider(bookingId));
    final saved = ref.watch(savedBookingProvider(bookingId));
    final failure = result.error;
    final refused =
        failure is RequestFailure &&
        const [401, 403, 404].contains(failure.statusCode);
    final unlocked = ref.watch(
      savedBookingsLockProvider.select((l) => l == SavedBookingsLock.unlocked),
    );
    final copy = refused ? null : saved.valueOrNull?.booking;
    final booking = result.valueOrNull ?? initial ?? (unlocked ? copy : null);
    if (booking != null) {
      return BookingDetailScreen(
        booking: booking,
        isHost: booking.userId != userId,
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Booking')),
      body: result.hasError && (refused || !saved.isLoading)
          ? MarketplaceStatusView(
              tone: FeedbackTone.error,
              icon: Icons.cloud_off_outlined,
              title: 'Could not open this booking',
              message: _failureMessage(result.error),
              action: copy == null ? null : const SavedBookingsUnlock(),
              onRetry: () => ref.invalidate(bookingRecordProvider(bookingId)),
            )
          : const Center(child: CircularProgressIndicator()),
    );
  }
}
