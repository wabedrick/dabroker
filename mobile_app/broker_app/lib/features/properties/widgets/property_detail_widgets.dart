import 'package:broker_app/core/utils/money_format.dart';
import 'package:broker_app/core/widgets/listing_detail_widgets.dart';
import 'package:flutter/material.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/data/models/property_price_history.dart';
import 'package:broker_app/features/properties/widgets/property_card.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

class VirtualTourSection extends StatelessWidget {
  final String? videoUrl;
  final String? virtualTourUrl;

  const VirtualTourSection({super.key, this.videoUrl, this.virtualTourUrl});

  @override
  Widget build(BuildContext context) {
    if (videoUrl == null && virtualTourUrl == null) {
      return const SizedBox.shrink();
    }

    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 32),
        Text(
          'Virtual Tour & Video',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            if (videoUrl != null)
              _LinkButton(
                icon: Icons.play_circle_outline,
                label: 'Watch video',
                url: videoUrl!,
                backgroundColor: colorScheme.error,
                foregroundColor: colorScheme.onError,
              ),
            if (virtualTourUrl != null)
              _LinkButton(
                icon: Icons.threed_rotation,
                label: '3D tour',
                url: virtualTourUrl!,
                backgroundColor: colorScheme.primary,
                foregroundColor: colorScheme.onPrimary,
              ),
          ],
        ),
      ],
    );
  }
}

class _LinkButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String url;
  final Color backgroundColor;
  final Color foregroundColor;

  const _LinkButton({
    required this.icon,
    required this.label,
    required this.url,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: () => launchUrl(Uri.parse(url)),
      icon: Icon(icon, color: foregroundColor),
      label: Text(label),
      style: ElevatedButton.styleFrom(
        backgroundColor: backgroundColor,
        foregroundColor: foregroundColor,
        padding: const EdgeInsets.symmetric(vertical: 12),
      ),
    );
  }
}

class NearbyPlacesSection extends StatelessWidget {
  const NearbyPlacesSection({super.key, required this.places});
  final List<Map<String, dynamic>> places;
  @override
  Widget build(BuildContext context) {
    if (places.isEmpty) return const SizedBox.shrink();
    return ListingDetailSection(
      title: 'Nearby places',
      child: ListingDetailFacts(
        facts: places
            .map(
              (place) => (
                label:
                    place['type']?.toString().replaceAll('_', ' ') ?? 'Nearby',
                value: [place['name'], place['distance']]
                    .where(
                      (value) => value != null && value.toString().isNotEmpty,
                    )
                    .join(' · '),
              ),
            )
            .toList(),
      ),
    );
  }
}

class PriceHistorySection extends StatelessWidget {
  const PriceHistorySection({
    super.key,
    required this.history,
    required this.currency,
  });
  final List<PropertyPriceHistory> history;
  final String currency;
  @override
  Widget build(BuildContext context) {
    if (history.isEmpty) return const SizedBox.shrink();
    final sorted = [...history]
      ..sort(
        (a, b) => (b.changedAt ?? DateTime(1970)).compareTo(
          a.changedAt ?? DateTime(1970),
        ),
      );
    String money(double value) => formatMoney(
      value,
      currency,
      compact: false,
      fractionDigits: value.remainder(1) == 0 ? 0 : 2,
    );
    String change(double value) =>
        '${value < 0
            ? '−'
            : value > 0
            ? '+'
            : ''}${money(value.abs())}';
    return ListingDetailSection(
      title: 'Price history',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sorted.first.newPrice != null && sorted.last.oldPrice != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ListingDetailFacts(
                facts: [
                  (
                    label: 'Total change',
                    value: change(
                      sorted.first.newPrice! - sorted.last.oldPrice!,
                    ),
                  ),
                ],
              ),
            ),
          for (final entry in sorted)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.newPrice == null
                        ? 'Price not recorded'
                        : money(entry.newPrice!),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  if (entry.changedAt != null)
                    Text(DateFormat.yMMMd().format(entry.changedAt!)),
                  if (entry.oldPrice != null && entry.newPrice != null)
                    Text(change(entry.newPrice! - entry.oldPrice!)),
                  const Divider(),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class SimilarPropertiesSection extends StatelessWidget {
  const SimilarPropertiesSection({
    super.key,
    required this.properties,
    required this.onTap,
    this.onCompare,
  });
  final List<Property> properties;
  final void Function(Property) onTap;
  final void Function(Property)? onCompare;
  @override
  Widget build(BuildContext context) {
    if (properties.isEmpty) return const SizedBox.shrink();
    return ListingDetailSection(
      title: 'Similar properties',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final property in properties)
            Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PropertyCard(
                    key: ValueKey(property.id),
                    property: property,
                    onTap: () => onTap(property),
                  ),
                  if (onCompare != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: OutlinedButton.icon(
                        onPressed: () => onCompare!(property),
                        icon: const Icon(Icons.compare_arrows),
                        label: const Text('Compare properties'),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
