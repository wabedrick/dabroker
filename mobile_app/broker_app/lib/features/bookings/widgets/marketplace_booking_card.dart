import 'package:go_router/go_router.dart';
import 'package:broker_app/app/routes.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/bookings/providers/booking_decision_provider.dart';
import 'package:broker_app/features/bookings/providers/booking_provider.dart';
import 'package:broker_app/features/bookings/widgets/booking_decision_dialog.dart';
import 'package:broker_app/features/bookings/models/booking_presentation.dart';
import 'package:broker_app/core/utils/status_badge.dart';
import 'package:broker_app/data/models/booking.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MarketplaceBookingCard extends ConsumerWidget {
  const MarketplaceBookingCard({
    super.key,
    required this.booking,
    this.isHost = false,
  });
  final Booking booking;
  final bool isHost;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(
      bookingDecisionProvider(booking.publicId).select((s) => s.isLoading),
    );
    final userId = ref.watch(authStateProvider.select((s) => s.user?.id));
    final hostActions =
        isHost && booking.lodging?.hostId == userId && userId != null;
    final presentation = ref.watch(bookingPresentationProvider(booking));
    final theme = Theme.of(context);
    final colors = bookingStatusBadgeColors(theme.colorScheme, booking.status);
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: InkWell(
        onTap: () async {
          final provider = isHost ? hostBookingsProvider : myBookingsProvider;
          // A saved copy is not handed over, so that it locks with the rest.
          final saved = ref.read(provider).savedAt != null;
          await context.push(
            AppRoutes.booking(booking.publicId),
            extra: saved ? null : booking,
          );
          if (!context.mounted) return;
          if (ref.exists(provider)) ref.read(provider.notifier).refresh();
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: colors.background,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  booking.status.replaceAll('_', ' '),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colors.foreground,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                booking.lodging?.title ?? 'Accommodation booking',
                style: theme.textTheme.titleLarge,
              ),
              if (isHost && booking.user != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('Guest: ${booking.user!.name}'),
                ),
              if (booking.lodgingRoom != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('Room: ${booking.lodgingRoom!.name}'),
                ),
              const SizedBox(height: 12),
              Text(presentation.dates, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 6),
              Text(
                '${booking.guestsCount} guests${booking.roomsCount == null ? '' : ' · ${booking.roomsCount} rooms'}',
              ),
              const SizedBox(height: 12),
              Text(
                presentation.price,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Booking #${booking.id}${booking.createdAt == null ? '' : ' · ${presentation.created}'}',
                style: theme.textTheme.bodySmall,
              ),
              if (hostActions && booking.status == 'pending') ...[
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: busy
                          ? null
                          : () => requestBookingDecision(
                              context,
                              ref,
                              booking,
                              'cancelled',
                              host: true,
                            ),
                      child: const Text('Reject'),
                    ),
                    FilledButton(
                      onPressed: busy
                          ? null
                          : () => requestBookingDecision(
                              context,
                              ref,
                              booking,
                              'confirmed',
                              host: true,
                            ),
                      child: Text(busy ? 'Updating…' : 'Confirm'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
