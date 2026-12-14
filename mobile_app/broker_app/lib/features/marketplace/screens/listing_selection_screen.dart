import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ListingSelectionScreen extends ConsumerStatefulWidget {
  const ListingSelectionScreen({
    super.key,
    required this.country,
    this.organization,
  });
  final String country;
  final String? organization;
  @override
  ConsumerState<ListingSelectionScreen> createState() =>
      _ListingSelectionState();
}

class _ListingSelectionState extends ConsumerState<ListingSelectionScreen> {
  late Future<Map<String, dynamic>> _options;
  final _selected = <String>{};
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _options = _load();
  }

  Future<Map<String, dynamic>> _load() async {
    final result = await ref
        .read(dioClientProvider)
        .dio
        .get(
          '/marketplace/subscriptions/listing-selection',
          queryParameters: {
            'country': widget.country,
            if (widget.organization != null)
              'organization': widget.organization,
          },
        );
    final data = Map<String, dynamic>.from(result.data['data'] as Map);
    _selected.clear();
    for (final item in data['properties'] as List) {
      if (item['is_available'] == true) _selected.add(item['id'] as String);
    }
    return data;
  }

  Future<void> _save() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Update active listings?'),
        content: const Text(
          'Only selected listings will remain available. Other property records are preserved as unavailable.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Back'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save selection'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(dioClientProvider)
          .dio
          .put(
            '/marketplace/subscriptions/listing-selection',
            data: {
              'country': widget.country,
              if (widget.organization != null)
                'organization': widget.organization,
              'properties': _selected.toList(),
            },
          );
      if (mounted) Navigator.pop(context, true);
    } on DioException catch (error) {
      if (!mounted) return;
      final data = error.response?.data;
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.error(
          content: Text(
            data is Map && data['message'] is String
                ? data['message'] as String
                : 'Could not save selection. Retry.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Choose active listings')),
    body: FutureBuilder<Map<String, dynamic>>(
      future: _options,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting)
          return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError)
          return Center(
            child: AppNotice.error(
              message: "Could not load listings.",
              actionLabel: 'Retry',
              onAction: () => setState(() {
                _options = _load();
              }),
            ),
          );
        final limit = snapshot.data!['limit'] as int?;
        final items = snapshot.data!['properties'] as List;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Selected ${_selected.length} · current limit ${limit ?? "not configured"}',
            ),
            if (items.isEmpty)
              const Text('No approved personal listings in this market.'),
            for (final item in items)
              CheckboxListTile(
                title: Text(item['title'] as String),
                value: _selected.contains(item['id']),
                onChanged: _busy
                    ? null
                    : (value) => setState(() {
                        if (value == true) {
                          _selected.add(item['id'] as String);
                        } else {
                          _selected.remove(item['id']);
                        }
                      }),
              ),
            FilledButton(
              onPressed:
                  _busy ||
                      limit == null ||
                      _selected.length > limit ||
                      items.isEmpty
                  ? null
                  : _save,
              child: const Text('Review selection'),
            ),
          ],
        );
      },
    ),
  );
}
