import 'package:broker_app/core/widgets/browse_listing_card.dart';
import 'package:broker_app/features/saved_listings/widgets/saved_listing_button.dart';
import 'package:broker_app/core/utils/image_helper.dart';
import 'package:broker_app/core/utils/money_format.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:flutter/material.dart';

class PropertyCard extends StatelessWidget {
  const PropertyCard({super.key, required this.property, this.onTap});
  final Property property;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final metadata = property.metadata ?? {};
    final asset = property.type == 'bank_property'
        ? metadata['asset_type']?.toString()
        : property.type;
    final land = asset == 'land';
    final facts = <String>[
      if (property.type == 'bank_property') 'Bank-owned',
      if (asset != null) _label(asset),
      if (!land && metadata['bedrooms'] != null) '${metadata['bedrooms']} beds',
      if (!land && metadata['bathrooms'] != null)
        '${metadata['bathrooms']} baths',
      if (property.size != null)
        '${formatArea(property.size)} ${property.sizeUnit ?? ''}'.trim(),
      if (land && metadata['tenure'] != null)
        _label(metadata['tenure'].toString()),
    ];
    final promotion = metadata['promotion_label'];
    final badges = <String>[
      property.category == 'rent' ? 'For rent' : 'For sale',
      if (promotion == 'Featured' || promotion == 'Sponsored') 'Sponsored',
      if (promotion != 'Featured' &&
          promotion != 'Sponsored' &&
          metadata['subscription_priority'] == true)
        'Priority listing',
      if (metadata['owner_identity_verified'] == true ||
          property.identityChecks?.identityVerified == true)
        'Verified owner',
    ];
    final price = property.price == null
        ? 'Price on request'
        : '${formatMoney(property.price, property.currency, fractionDigits: property.price!.remainder(1) == 0 ? 0 : 2, compact: false)}${property.category == 'rent' ? ' / month' : ''}';
    return BrowseListingCard(
      title: property.title,
      location: [property.city, property.state]
          .whereType<String>()
          .where((text) => text.trim().isNotEmpty)
          .toSet()
          .join(', '),
      price: price,
      facts: facts,
      badges: badges,
      secondaryPrice: property.distance == null
          ? null
          : '${property.distance!.toStringAsFixed(1)} km from your search location',
      imageTag: 'property_image_${property.id}',
      images:
          property.gallery
              ?.map(
                (media) =>
                    ImageHelper.fixUrl(media.previewUrl ?? media.url ?? ''),
              )
              .where((url) => url.isNotEmpty)
              .toList() ??
          [],
      onTap: onTap,
      saveButton: SavedListingButton(
        kind: 'properties',
        id: property.id,
        initialValue: property.isFavorited == true,
      ),
    );
  }
}

String _label(String text) => text
    .split('_')
    .map(
      (word) =>
          word.isEmpty ? '' : '${word[0].toUpperCase()}${word.substring(1)}',
    )
    .join(' ');
