import 'package:broker_app/features/properties/models/property_query_params.dart';
import 'package:broker_app/features/properties/screens/property_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/property_discovery_providers.dart';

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
        return Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Featured properties · sponsored placements'),
              SizedBox(
                height: 88,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final property = items[index];
                    return SizedBox(
                      width: 220,
                      child: Card(
                        child: ListTile(
                          title: Text(
                            property.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(property.city ?? ''),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => PropertyDetailScreen(
                                propertyId: property.id,
                                initialProperty: property,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
