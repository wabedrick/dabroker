import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/utils/money_format.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/features/lodgings/providers/lodging_list_provider.dart';
import 'package:broker_app/features/lodgings/screens/add_lodging_screen.dart';
import 'package:broker_app/features/lodgings/screens/host_lodging_room_list_screen.dart';
import 'package:broker_app/features/bookings/screens/host_booking_list_screen.dart';
import 'package:broker_app/features/lodgings/screens/lodging_detail_screen.dart';
import 'package:broker_app/features/marketplace/screens/marketplace_verification_screen.dart';
import 'package:broker_app/features/marketplace/widgets/owner_listing_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class HostLodgingListScreen extends ConsumerWidget {
  const HostLodgingListScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(hostLodgingListProvider);
    final notifier = ref.read(hostLodgingListProvider.notifier);
    Future<void> add() async {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const AddLodgingScreen()),
      );
      if (context.mounted) ref.invalidate(hostLodgingListProvider);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('My Lodgings')),
      floatingActionButton: FloatingActionButton(
        onPressed: add,
        tooltip: 'Add lodging',
        child: const Icon(Icons.add),
      ),
      body: OwnerListingList<Lodging>(
        state: state,
        refresh: notifier.refresh,
        loadMore: notifier.loadMore,
        emptyText:
            'Your lodgings will appear here. Add your first lodging to get started.',
        itemBuilder: (_, lodging) => _HostLodgingCard(lodging: lodging),
      ),
    );
  }
}

class _HostLodgingCard extends ConsumerWidget {
  const _HostLodgingCard({required this.lodging});
  final Lodging lodging;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(
      hostLodgingListProvider.select((s) => s.busyIds.contains(lodging.id)),
    );
    Future<void> open(Widget screen) async {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
      if (context.mounted) ref.read(hostLodgingListProvider.notifier).refresh();
    }

    final media = lodging.media;
    return OwnerListingCard(
      title: lodging.title,
      location: [
        lodging.city,
        lodging.country,
      ].whereType<String>().where((s) => s.isNotEmpty).join(', '),
      status: lodging.status ?? 'draft',
      available: lodging.isAvailable,
      category: lodging.type,
      imageUrl: media?.isNotEmpty == true
          ? media!.first.previewUrl ?? media.first.url
          : null,
      price: lodging.pricePerNight == null
          ? 'Price not set'
          : '${formatMoney(lodging.pricePerNight, lodging.currency, fractionDigits: 0, compact: false)} / night',
      onOpen: () => open(
        LodgingDetailScreen(lodgingId: lodging.id, initialLodging: lodging),
      ),
      actions: PopupMenuButton<String>(
        tooltip: 'Lodging actions',
        enabled: !busy,
        onSelected: (action) async {
          if (action == 'availability') {
            try {
              await ref
                  .read(hostLodgingListProvider.notifier)
                  .changeAvailability(lodging.id, lodging.isAvailable != true);
              if (context.mounted && ref.exists(lodgingListProvider)) {
                ref.read(lodgingListProvider.notifier).refresh();
              }
            } catch (_) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showAppSnackBar(
                  AppSnackBar.error(
                    content: const Text(
                      'Could not change availability. Please retry.',
                    ),
                  ),
                );
              }
            }
          }
          if (action == 'edit') open(AddLodgingScreen(lodging: lodging));
          if (action == 'documents') {
            open(
              MarketplaceVerificationScreen(
                kind: 'lodging',
                subject: lodging.id,
              ),
            );
          }
          if (action == 'verify') open(const MarketplaceVerificationScreen());
        },
        itemBuilder: (_) => [
          PopupMenuItem(
            value: 'availability',
            child: Text(
              lodging.isAvailable == true
                  ? 'Mark unavailable'
                  : 'Mark available',
            ),
          ),
          const PopupMenuItem(value: 'edit', child: Text('Edit lodging')),
          if (lodging.identityChecks?.identityVerified != true)
            const PopupMenuItem(
              value: 'verify',
              child: Text('Verify owner account'),
            ),
          const PopupMenuItem(
            value: 'documents',
            child: Text('Optional ownership evidence'),
          ),
        ],
      ),
      buttons: [
        TextButton.icon(
          onPressed: () => open(HostLodgingRoomListScreen(lodging: lodging)),
          icon: const Icon(Icons.meeting_room_outlined, size: 18),
          label: const Text('Manage rooms'),
        ),
        TextButton.icon(
          onPressed: () => open(
            HostBookingListScreen(
              lodgingId: lodging.id,
              lodgingTitle: lodging.title,
            ),
          ),
          icon: const Icon(Icons.event_note_outlined, size: 18),
          label: const Text('Bookings'),
        ),
      ],
    );
  }
}
