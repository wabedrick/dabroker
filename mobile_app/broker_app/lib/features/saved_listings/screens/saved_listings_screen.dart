import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/features/lodgings/widgets/lodging_card.dart';
import 'package:broker_app/features/properties/screens/property_detail_screen.dart';
import 'package:broker_app/features/properties/widgets/property_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/saved_listing.dart';
import '../providers/saved_listing_providers.dart';

class SavedListingsScreen extends ConsumerWidget {
  const SavedListingsScreen({super.key});

  Widget _card(BuildContext context, SavedListing item) => switch (item) {
    SavedLodging(:final lodging) => LodgingCard(
      key: ValueKey(lodging.id),
      lodging: lodging,
    ),
    SavedProperty(:final property) => PropertyCard(
      key: ValueKey(property.id),
      property: property,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PropertyDetailScreen(
            propertyId: property.id,
            initialProperty: property,
          ),
        ),
      ),
    ),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(savedListingsProvider);
    final controller = ref.read(savedListingsProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: const Text('Saved listings')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'properties', label: Text('Properties')),
                  ButtonSegment(value: 'lodgings', label: Text('Lodgings')),
                ],
                selected: {state.kind},
                onSelectionChanged: (value) =>
                    controller.load(kind: value.first),
              ),
            ),
          ),
          Expanded(
            child: state.result.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, __) => Center(
                child: AppNotice.error(
                  message: 'Could not load saved listings.',
                  actionLabel: 'Retry',
                  onAction: controller.load,
                ),
              ),
              data: (page) {
                final items = page.items
                    .where(
                      (item) =>
                          ref.watch(
                            savedListingProvider((
                              kind: state.kind,
                              id: item.id,
                            )).select((value) => value.saved),
                          ) !=
                          false,
                    )
                    .toList(growable: false);
                final count = items.isEmpty ? 1 : items.length;
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: count + 2,
                  itemBuilder: (context, index) {
                    if (index < count) {
                      if (items.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'Nothing saved here yet. Tap a heart while browsing to keep a listing.',
                          ),
                        );
                      }
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 20),
                        child: _card(context, items[index]),
                      );
                    }
                    if (index == count) {
                      return Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 12,
                        children: [
                          TextButton(
                            onPressed: state.page > 1
                                ? () => controller.load(page: state.page - 1)
                                : null,
                            child: const Text('Previous'),
                          ),
                          TextButton(
                            onPressed: state.page < page.lastPage
                                ? () => controller.load(page: state.page + 1)
                                : null,
                            child: const Text('Next'),
                          ),
                        ],
                      );
                    }
                    return TextButton(
                      onPressed: controller.load,
                      child: const Text('Refresh saved listings'),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
