import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/utils/device_time.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/bookings/providers/booking_provider.dart';
import 'package:broker_app/features/bookings/widgets/marketplace_booking_card.dart';
import 'package:broker_app/features/bookings/widgets/saved_bookings_unlock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
    final userId = ref.watch(authStateProvider.select((s) => s.user?.id));
    if (userId == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Bookings')),
        body: const Center(child: Text('Sign in to view your bookings.')),
      );
    }
    final provider = isHost ? hostBookingsProvider : myBookingsProvider;
    final state = ref.watch(provider);
    final notifier = ref.read(provider.notifier);
    final items = ref.watch(
      bookingRowsProvider((host: isHost, lodgingId: lodgingId)),
    );
    final label = isHost ? 'reservations' : 'bookings';
    return Scaffold(
      appBar: AppBar(
        title: Text(
          lodgingTitle == null
              ? (isHost ? 'Reservations' : 'My bookings')
              : 'Reservations · $lodgingTitle',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (isHost)
            IconButton(
              tooltip: 'Payout details',
              onPressed: () => context.push(AppRoutes.payoutAccount),
              icon: const Icon(Icons.account_balance_wallet_outlined),
            ),
          IconButton(
            tooltip: 'Refresh $label',
            onPressed: state.loading || state.refreshing
                ? null
                : notifier.refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: state.loading && items.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: notifier.refresh,
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                itemCount: items.length + 2,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Column(
                      children: [
                        if (state.refreshing) const LinearProgressIndicator(),
                        if (state.failed)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Column(
                              children: [
                                Text(
                                  items.isEmpty
                                      ? 'Could not load $label'
                                      : state.savedAt != null
                                      ? 'Could not reach DaBroker. These $label were saved on this phone on ${formatDeviceTime(state.savedAt!)} and may have changed.'
                                      : 'Could not refresh. Your previous $label are still here.',
                                  textAlign: TextAlign.center,
                                ),
                                TextButton.icon(
                                  onPressed:
                                      state.loadingMore || state.refreshing
                                      ? null
                                      : state.hasMore
                                      ? notifier.loadMore
                                      : notifier.refresh,
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('Retry'),
                                ),
                              ],
                            ),
                          ),
                        if (state.savedLocked) const SavedBookingsUnlock(),
                        if (items.isEmpty && !state.failed)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 48),
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.calendar_month_outlined,
                                  size: 44,
                                ),
                                const SizedBox(height: 20),
                                Text(
                                  state.hasMore
                                      ? 'No matching $label on these pages'
                                      : 'No $label yet',
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  state.hasMore
                                      ? 'Load more to check the remaining results.'
                                      : 'Your accommodation $label will appear here.',
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                      ],
                    );
                  }
                  if (index <= items.length) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: MarketplaceBookingCard(
                        key: ValueKey(items[index - 1].publicId),
                        booking: items[index - 1],
                        isHost: isHost,
                      ),
                    );
                  }
                  if (state.loadingMore) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (state.hasMore) {
                    return Center(
                      child: OutlinedButton.icon(
                        onPressed: notifier.loadMore,
                        icon: const Icon(Icons.expand_more),
                        label: Text(
                          state.failed ? 'Retry next page' : 'Load more $label',
                        ),
                      ),
                    );
                  }
                  return const SizedBox.shrink();
                },
              ),
            ),
    );
  }
}
