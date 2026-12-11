import 'package:broker_app/core/widgets/marketplace_status_view.dart';
import 'package:broker_app/features/bookings/providers/booking_provider.dart';
import 'package:broker_app/features/bookings/widgets/marketplace_booking_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class BookingListScreen extends ConsumerWidget {
  const BookingListScreen({
    super.key,
    this.isHost = false,
    this.lodgingId,
    this.lodgingTitle,
  });
  final bool isHost;
  final String? lodgingId, lodgingTitle;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = isHost ? hostBookingsProvider : myBookingsProvider;
    final label = isHost ? 'reservations' : 'bookings';
    Future<void> refresh() async {
      await ref.refresh(provider.future).then((_) {});
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          lodgingTitle == null
              ? (isHost ? 'Reservations' : 'My bookings')
              : 'Reservations · $lodgingTitle',
        ),
      ),
      body: ref
          .watch(provider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => MarketplaceStatusView(
              icon: Icons.cloud_off_outlined,
              title: 'Could not load $label',
              message: 'Check your connection and try again.',
              onRetry: refresh,
            ),
            data: (bookings) {
              final items = bookings
                  .where(
                    (booking) =>
                        lodgingId == null ||
                        booking.lodging?.id == lodgingId ||
                        booking.lodgingId.toString() == lodgingId,
                  )
                  .toList();
              return RefreshIndicator(
                onRefresh: refresh,
                child: items.isEmpty
                    ? MarketplaceStatusView(
                        icon: Icons.calendar_month_outlined,
                        title: 'No $label yet',
                        message: 'Your accommodation $label will appear here.',
                      )
                    : ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(16),
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 16),
                        itemBuilder: (_, index) => MarketplaceBookingCard(
                          key: ValueKey(items[index].publicId),
                          booking: items[index],
                          isHost: isHost,
                        ),
                      ),
              );
            },
          ),
    );
  }
}
