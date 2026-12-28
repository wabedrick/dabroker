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
    final beds = metadata['bedrooms'], baths = metadata['bathrooms'];
    final facts = <BrowseFact>[
      if (property.type == 'bank_property')
        (icon: Icons.account_balance_outlined, label: 'Bank-owned'),
      if (!land && beds != null)
        (
          icon: Icons.bed_outlined,
          label: '$beds ${'$beds' == '1' ? 'bed' : 'beds'}',
        ),
      if (!land && baths != null)
        (
          icon: Icons.bathtub_outlined,
          label: '$baths ${'$baths' == '1' ? 'bath' : 'baths'}',
        ),
      if (property.size != null)
        (
          icon: Icons.square_foot_outlined,
          label: '${formatArea(property.size)} ${property.sizeUnit ?? ''}'
              .trim(),
        ),
      if (land && metadata['tenure'] != null)
        (
          icon: Icons.description_outlined,
          label: _label(metadata['tenure'].toString()),
        ),
    ];
    final promotion = metadata['promotion_label'];
    final badges = <BrowseBadge>[
      (
        icon: null,
        label: property.category == 'rent' ? 'For rent' : 'For sale',
      ),
      if (promotion == 'Featured' || promotion == 'Sponsored')
        (icon: null, label: 'Sponsored'),
      if (promotion != 'Featured' &&
          promotion != 'Sponsored' &&
          metadata['subscription_priority'] == true)
        (icon: null, label: 'Priority listing'),
      if (metadata['owner_identity_verified'] == true ||
          property.identityChecks?.identityVerified == true)
        (icon: Icons.verified_rounded, label: 'Verified owner'),
    ];
    final price = property.price == null
        ? 'Price on request'
        : '${formatMoney(property.price, property.currency, fractionDigits: property.price!.remainder(1) == 0 ? 0 : 2, compact: false)}${property.category == 'rent' ? ' / month' : ''}';
    return BrowseListingCard(
      title: property.title,
      kind: asset == null ? null : _label(asset),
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
