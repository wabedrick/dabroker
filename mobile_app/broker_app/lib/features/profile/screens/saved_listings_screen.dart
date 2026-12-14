import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/widgets/saved_listing_button.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/features/properties/widgets/property_card.dart';
import 'package:broker_app/features/properties/screens/property_detail_screen.dart';
import 'package:broker_app/features/lodgings/widgets/lodging_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SavedListingsScreen extends ConsumerStatefulWidget {
  const SavedListingsScreen({super.key});
  @override
  ConsumerState<SavedListingsScreen> createState() => _SavedListingsState();
}

class _SavedListingsState extends ConsumerState<SavedListingsScreen> {
  String _kind = 'properties';
  int _page = 1;
  late Future<Map<String, dynamic>> _results;
  @override
  void initState() {
    super.initState();
    _results = _load();
  }

  Future<Map<String, dynamic>> _load() async {
    final response = await ref
        .read(dioClientProvider)
        .dio
        .get('/favorites/$_kind', queryParameters: {'page': _page});
    return Map<String, dynamic>.from(response.data as Map);
  }

  void _refresh() => setState(() => _results = _load());
  Widget _card(Map<String, dynamic> item) {
    if (_kind == 'lodgings') {
      return LodgingCard(
        key: ValueKey(item['id']),
        lodging: Lodging.fromJson(item),
      );
    }
    final property = Property.fromJson(item);
    return PropertyCard(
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
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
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
              selected: {_kind},
              onSelectionChanged: (value) => setState(() {
                _kind = value.first;
                _page = 1;
                _results = _load();
              }),
            ),
          ),
        ),
        Expanded(
          child: FutureBuilder<Map<String, dynamic>>(
            future: _results,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: AppNotice.error(
                    message: "Could not load saved listings.",
                    actionLabel: 'Retry',
                    onAction: _refresh,
                  ),
                );
              }
              final results = snapshot.data!;
              final items = (results['data'] as List)
                  .where(
                    (item) =>
                        ref
                            .watch(
                              savedListingProvider((
                                kind: _kind,
                                id: item['id'].toString(),
                              )),
                            )
                            .saved !=
                        false,
                  )
                  .toList();
              final meta = results['meta'] as Map? ?? {};
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                children: [
                  if (items.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Nothing saved here yet. Tap a heart while browsing to keep a listing.',
                      ),
                    ),
                  for (final item in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 20),
                      child: _card(Map<String, dynamic>.from(item as Map)),
                    ),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 12,
                    children: [
                      TextButton(
                        onPressed: _page > 1
                            ? () {
                                _page--;
                                _refresh();
                              }
                            : null,
                        child: const Text('Previous'),
                      ),
                      TextButton(
                        onPressed: _page < (meta['last_page'] as int? ?? 1)
                            ? () {
                                _page++;
                                _refresh();
                              }
                            : null,
                        child: const Text('Next'),
                      ),
                    ],
                  ),
                  TextButton(
                    onPressed: _refresh,
                    child: const Text('Refresh saved listings'),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    ),
  );
}
