import 'package:broker_app/core/widgets/browse_listing_card.dart';
import 'package:broker_app/features/saved_listings/widgets/saved_listing_button.dart';
import 'package:broker_app/core/utils/image_helper.dart';
import 'package:broker_app/core/utils/money_format.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/features/lodgings/screens/lodging_detail_screen.dart';
import 'package:flutter/material.dart';

class LodgingCard extends StatelessWidget {
  const LodgingCard({super.key, required this.lodging});
  final Lodging lodging;
  @override
  Widget build(BuildContext context) {
    final quote = lodging.stayQuote;
    final total = double.tryParse('${quote?['total']}');
    return BrowseListingCard(
      title: lodging.title,
      location: [
        lodging.city,
        lodging.country,
      ].whereType<String>().where((text) => text.trim().isNotEmpty).join(', '),
      price: lodging.pricePerNight == null
          ? 'Price on request'
          : '${formatMoney(lodging.pricePerNight, lodging.currency, fractionDigits: lodging.pricePerNight!.remainder(1) == 0 ? 0 : 2, compact: false)} / night',
      secondaryPrice: total == null
          ? 'Per room, per night · excluding taxes'
          : '${formatMoney(total, quote?['currency']?.toString(), fractionDigits: total.remainder(1) == 0 ? 0 : 2, compact: false)} for ${quote?['nights']} ${quote?['nights'] == 1 ? 'night' : 'nights'} · 1 room · excluding taxes. Room selection may change the total.',
      facts: [
        if (lodging.type != null)
          const {
                'bnb': 'B&B',
                'guest_house': 'Guesthouse',
                'guesthouse': 'Guesthouse',
                'hotel': 'Hotel',
                'lodge': 'Lodge',
                'resort': 'Resort',
                'villa': 'Villa',
                'cabin': 'Cabin',
                'campsite': 'Campsite',
              }[lodging.type] ??
              lodging.type!,
        if (lodging.maxGuests != null) 'Up to ${lodging.maxGuests} guests',
        ...?lodging.amenities?.take(2),
      ],
      badges: [if (lodging.host?.isSuperhost == true) 'Superhost'],
      rating: lodging.ratingsCount > 0
          ? '★ ${lodging.averageRating.toStringAsFixed(1)} · ${lodging.ratingsCount} ${lodging.ratingsCount == 1 ? 'review' : 'reviews'}'
          : 'Not yet reviewed',
      imageTag: 'lodging_image_${lodging.id}',
      images:
          lodging.media
              ?.map(
                (media) => ImageHelper.fixUrl(media.previewUrl ?? media.url),
              )
              .toList() ??
          [],
      saveButton: SavedListingButton(
        kind: 'lodgings',
        id: lodging.id,
        initialValue: lodging.isFavorited,
      ),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => LodgingDetailScreen(
            lodgingId: lodging.id,
            initialLodging: lodging,
          ),
        ),
      ),
    );
  }
}
