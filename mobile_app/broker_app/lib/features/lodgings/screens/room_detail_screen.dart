import 'package:broker_app/core/utils/image_helper.dart';
import 'package:broker_app/core/utils/money_format.dart';
import 'package:broker_app/core/widgets/listing_detail_gallery.dart';
import 'package:broker_app/core/widgets/listing_detail_widgets.dart';
import 'package:broker_app/data/models/lodging_room.dart';
import 'package:flutter/material.dart';

class RoomDetailScreen extends StatelessWidget {
  const RoomDetailScreen({
    super.key,
    required this.room,
    this.onBookPressed,
    this.availabilityLabel,
  });
  final LodgingRoom room;
  final VoidCallback? onBookPressed;
  final String? availabilityLabel;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(room.name)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListingDetailGallery(
                  heroTag: 'lodging_room_${room.id}',
                  images:
                      room.media
                          ?.map((media) => ImageHelper.fixUrl(media.url))
                          .where((url) => url.isNotEmpty)
                          .toList() ??
                      const [],
                ),
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListingDetailHeader(
                        title: room.name,
                        category: 'ROOM',
                        price: formatMoney(room.price, room.currency),
                        caption: 'Per night',
                      ),
                      const SizedBox(height: 24),
                      Wrap(
                        spacing: 24,
                        runSpacing: 16,
                        children: [
                          if (room.capacity != null)
                            _RoomFact(
                              icon: Icons.person_outline,
                              label: 'Sleeps ${room.capacity}',
                            ),
                          if (room.roomType != null)
                            _RoomFact(
                              icon: Icons.meeting_room_outlined,
                              label: room.roomType!,
                            ),
                          if (room.bedType != null)
                            _RoomFact(
                              icon: Icons.bed_outlined,
                              label: room.bedType!,
                            ),
                        ],
                      ),
                      if (availabilityLabel != null)
                        ListingDetailSection(
                          title: 'Availability for your dates',
                          child: Text(availabilityLabel!),
                        ),
                      if (room.description?.isNotEmpty == true)
                        ListingDetailSection(
                          title: 'About this room',
                          child: Text(room.description!),
                        ),
                      if (room.features?.isNotEmpty == true)
                        ListingDetailSection(
                          title: 'Room Features',
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final feature in room.features!)
                                Chip(
                                  label: Text(feature),
                                  avatar: const Icon(
                                    Icons.check_circle_outline,
                                    size: 18,
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: onBookPressed == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  onPressed: onBookPressed,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  child: const Text('Book this Room'),
                ),
              ),
            ),
    );
  }
}

class _RoomFact extends StatelessWidget {
  const _RoomFact({required this.icon, required this.label});
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 240),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 8),
        Flexible(child: Text(label)),
      ],
    ),
  );
}
