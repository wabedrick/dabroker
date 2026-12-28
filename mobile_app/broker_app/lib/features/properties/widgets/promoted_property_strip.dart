import 'package:broker_app/features/properties/models/property_query_params.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/property_discovery_providers.dart';
import 'featured_property_card.dart';

class PromotedPropertyStrip extends ConsumerWidget {
  const PromotedPropertyStrip({super.key, required this.params});
  final PropertyQueryParams params;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final results = ref.watch(promotedPropertiesProvider(promotedKey(params)));
    return results.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (items) {
        if (items.isEmpty) return const SizedBox.shrink();
        final width = (MediaQuery.sizeOf(context).width * .76).clamp(
          0.0,
          300.0,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: Text(
                'Featured properties',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  for (final property in items)
                    FeaturedPropertyCard(property: property, width: width),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
