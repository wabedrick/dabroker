import 'package:broker_app/core/utils/money_format.dart';
import 'package:broker_app/core/utils/status_badge.dart';
import 'package:broker_app/data/models/booking.dart';
import 'package:broker_app/features/bookings/providers/booking_provider.dart';
import 'package:broker_app/features/bookings/screens/booking_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

class MarketplaceBookingCard extends ConsumerStatefulWidget {
  const MarketplaceBookingCard({
    super.key,
    required this.booking,
    this.isHost = false,
  });
  final Booking booking;
  final bool isHost;
  @override
  ConsumerState<MarketplaceBookingCard> createState() => _BookingCardState();
}

class _BookingCardState extends ConsumerState<MarketplaceBookingCard> {
  bool _busy = false;
  Future<void> _update(String status) async {
    if (_busy) return;
    setState(() => _busy = true);
    final success = await ref
        .read(bookingProvider.notifier)
        .updateStatus(widget.booking.publicId, status);
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? 'Reservation $status.'
              : 'Could not update the reservation. Please retry.',
        ),
      ),
    );
    if (success) {
      ref.invalidate(hostBookingsProvider);
      ref.invalidate(myBookingsProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final booking = widget.booking;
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
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                BookingDetailScreen(booking: booking, isHost: widget.isHost),
          ),
        ),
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
              if (widget.isHost && booking.user != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('Guest: ${booking.user!.name}'),
                ),
              const SizedBox(height: 12),
              Text(
                '${DateFormat.yMMMd().format(booking.checkIn)} – ${DateFormat.yMMMd().format(booking.checkOut)}',
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: 6),
              Text(
                '${booking.guestsCount} guests${booking.roomsCount == null ? '' : ' · ${booking.roomsCount} rooms'}',
              ),
              const SizedBox(height: 12),
              Text(
                formatMoney(
                  booking.totalPrice,
                  booking.priceCurrency ?? booking.lodging?.currency,
                  compact: false,
                  fractionDigits: booking.totalPrice.remainder(1) == 0 ? 0 : 2,
                ),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Booking #${booking.id}${booking.createdAt == null ? '' : ' · ${DateFormat.yMMMd().format(booking.createdAt!.toLocal())}'}',
                style: theme.textTheme.bodySmall,
              ),
              if (widget.isHost && booking.status == 'pending') ...[
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: _busy ? null : () => _update('cancelled'),
                      child: const Text('Reject'),
                    ),
                    FilledButton(
                      onPressed: _busy ? null : () => _update('confirmed'),
                      child: Text(_busy ? 'Updating…' : 'Confirm'),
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
