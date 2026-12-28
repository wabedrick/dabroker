import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/utils/image_helper.dart';
import 'package:broker_app/core/utils/money_format.dart';
import 'package:broker_app/core/widgets/highlight_cards.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

String? propertyCoverPhoto(Property? property) {
  final media = property?.gallery?.firstOrNull;
  final url = media?.previewUrl ?? media?.url;
  return url == null || url.isEmpty ? null : ImageHelper.fixUrl(url);
}

/// A sponsored property as one large photo, on Home and in Explore.
class FeaturedPropertyCard extends StatelessWidget {
  const FeaturedPropertyCard({
    super.key,
    required this.property,
    required this.width,
  });
  final Property property;
  final double width;

  @override
  Widget build(BuildContext context) => FeaturedCard(
    title: property.title,
    place: [property.city, property.state]
        .whereType<String>()
        .where((part) => part.trim().isNotEmpty)
        .toSet()
        .join(', '),
    price: listingPrice(
      property.price,
      property.currency,
      per: property.category == 'rent' ? 'month' : null,
    ),
    photo: propertyCoverPhoto(property),
    width: width,
    onTap: () => context.push(AppRoutes.property(property.id), extra: property),
  );
}
