import 'package:broker_app/core/utils/image_helper.dart';
import 'package:broker_app/core/widgets/browse_listing_card.dart';
import 'package:broker_app/features/saved_listings/widgets/saved_listing_button.dart';
import 'package:flutter/material.dart';
import 'package:broker_app/core/utils/device_time.dart';
import '../models/auction.dart';
import '../models/auction_display.dart';

export '../models/auction_display.dart' show auctionMoney;

String auctionStatus(Auction auction) => auction.isLive
    ? 'Live'
    : auction.isUpcoming
    ? 'Upcoming'
    : switch (auction.status) {
        'completed' => 'Completed',
        'unsold' => 'Unsold',
        'cancelled' => 'Cancelled',
        _ => 'Ended',
      };

class AuctionCard extends StatelessWidget {
  const AuctionCard({super.key, required this.auction, this.onTap});
  final Auction auction;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final property = auction.property;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: BrowseListingCard(
        title: property?.title ?? 'Property auction',
        location: [property?.city, property?.state]
            .whereType<String>()
            .where((part) => part.trim().isNotEmpty)
            .toSet()
            .join(', '),
        price: auctionMoney(auction.currentEffectivePrice, auction.currency),
        secondaryPrice:
            '${auction.totalBids == 0 ? 'Starting bid' : 'Highest bid'} · ${auction.totalBids} ${auction.totalBids == 1 ? 'bid' : 'bids'}',
        facts: [
          (
            icon: Icons.schedule_rounded,
            label:
                '${auction.isUpcoming ? 'Starts' : 'Ends'} ${formatDeviceTime(auction.isUpcoming ? auction.startTime : auction.endTime)}',
          ),
        ],
        badges: [
          (
            icon: auction.isLive ? Icons.gavel_rounded : null,
            label: auctionStatus(auction),
          ),
        ],
        imageTag: 'auction_image_${auction.publicId}',
        images:
            property?.gallery
                ?.map(
                  (image) =>
                      ImageHelper.fixUrl(image.previewUrl ?? image.url ?? ''),
                )
                .where((url) => url.isNotEmpty)
                .toList() ??
            [],
        saveButton: property == null
            ? const SizedBox.shrink()
            : SavedListingButton(
                kind: 'properties',
                id: property.id,
                initialValue: property.isFavorited == true,
              ),
        onTap: onTap,
      ),
    );
  }
}
