import 'dart:convert';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/properties/models/property_query_params.dart';
import 'package:broker_app/features/properties/screens/property_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final _promotedProvider = FutureProvider.autoDispose.family<List<Property>, String>((ref, encoded) async {
  final params = Map<String, dynamic>.from(jsonDecode(encoded) as Map);
  final dio = ref.read(dioClientProvider).dio;
  var response = await dio.get('/properties/promoted', queryParameters: {...params, 'placement': 'homepage'});
  var items = response.data['data'] as List;
  if (items.isEmpty) {
    response = await dio.get('/properties/promoted', queryParameters: {...params, 'placement': 'featured'});
    items = response.data['data'] as List;
  }
  return items.map((item) => Property.fromJson(Map<String, dynamic>.from(item as Map))).toList();
});

void refreshPromotedProperties(WidgetRef ref, PropertyQueryParams params) {
  ref.invalidate(_promotedProvider(jsonEncode(params.toQueryParameters())));
}

class PromotedPropertyStrip extends ConsumerWidget {
  const PromotedPropertyStrip({super.key, required this.params});
  final PropertyQueryParams params;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final results = ref.watch(_promotedProvider(jsonEncode(params.toQueryParameters())));
    return results.when(loading: () => const SizedBox.shrink(), error: (_, _) => const SizedBox.shrink(), data: (items) {
      if (items.isEmpty) return const SizedBox.shrink();
      return Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Featured properties · sponsored placements'),
        SizedBox(height: 88, child: ListView.separated(scrollDirection: Axis.horizontal, itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8), itemBuilder: (context, index) {
            final property = items[index];
            return SizedBox(width: 220, child: Card(child: ListTile(title: Text(property.title, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text(property.city ?? ''), onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PropertyDetailScreen(propertyId: property.id, initialProperty: property))))));
          })),
      ]));
    });
  }
}
