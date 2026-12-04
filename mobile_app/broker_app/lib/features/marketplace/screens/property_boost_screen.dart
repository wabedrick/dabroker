import 'package:broker_app/core/providers/app_providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'promotion_packages_screen.dart';

class PropertyBoostScreen extends ConsumerStatefulWidget {
  const PropertyBoostScreen({super.key, required this.propertyId});
  final String propertyId;
  @override
  ConsumerState<PropertyBoostScreen> createState() => _PropertyBoostScreenState();
}

class _PropertyBoostScreenState extends ConsumerState<PropertyBoostScreen> {
  late Future<List<dynamic>> _history;
  String _key = const Uuid().v4();
  DateTime? _start;
  bool _busy = false;
  bool _reserved = false;

  @override
  void initState() { super.initState(); _history = _load(); }
  Future<List<dynamic>> _load() async {
    final response = await ref.read(dioClientProvider).dio.get('/marketplace/promotions', queryParameters: {'property': widget.propertyId});
    return response.data['data'] as List<dynamic>;
  }

  Future<void> _schedule() async {
    final now = DateTime.now();
    final date = await showDatePicker(context: context, firstDate: now, lastDate: DateTime(now.year, now.month + 1, 0), initialDate: _start ?? now);
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_start ?? now));
    if (time == null || !mounted) return;
    setState(() {
      _start = DateTime(date.year, date.month, date.day, time.hour, time.minute);
      _key = const Uuid().v4();
      _reserved = false;
    });
  }

  Future<void> _reserve() async {
    if (_busy || _reserved) return;
    setState(() => _busy = true);
    try {
      await ref.read(dioClientProvider).dio.post('/marketplace/properties/${widget.propertyId}/included-boost', data: {
        'idempotency_key': _key, if (_start != null) 'starts_at': _start!.toUtc().toIso8601String(),
      });
      if (!mounted) return;
      setState(() { _reserved = true; _history = _load(); });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Included boost reserved. No payment was charged.')));
    } on DioException catch (error) {
      if (!mounted) return;
      final data = error.response?.data;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        data is Map && data['message'] is String ? data['message'] as String : 'Could not reserve the boost. Retry with the same schedule.')));
    } finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Included property boost')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      const Text('Use a standard search boost included with your subscription. Availability and allowance are checked before reservation. No payment is taken.'),
      const Text('Only approved, available and eligible properties can appear as Sponsored. A boost does not guarantee enquiries or a sale.'),
      TextButton(onPressed: _busy ? null : _schedule, child: Text(_start == null ? 'Start now · choose a later time' : 'Start: ${_start!.toLocal()}')),
      FilledButton(onPressed: _busy || _reserved ? null : _reserve, child: Text(_reserved ? 'Boost reserved' : 'Use included boost')),
      if (_busy) const LinearProgressIndicator(),
      const SizedBox(height: 20),
      OutlinedButton(onPressed: _busy ? null : () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PromotionPackagesScreen(propertyId: widget.propertyId))), child: const Text('View promotion packages')),
      const Text('Recent promotion history'),
      const Text('Impressions count sponsored search results delivered by the server. Views and enquiries count activity during the promotion, not unique visitors or confirmed advertising conversions.'),
      FutureBuilder<List<dynamic>>(future: _history, builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const LinearProgressIndicator();
        if (snapshot.hasError) return TextButton(onPressed: () => setState(() { _history = _load(); }), child: const Text('Could not load promotions. Retry'));
        final items = snapshot.data ?? [];
        if (items.isEmpty) return const Text('No promotions yet.');
        return Column(children: [for (final item in items) ListTile(
          title: Text(item['state'] as String),
          subtitle: Text('${DateTime.parse(item['starts_at'] as String).toLocal()} — ${DateTime.parse(item['ends_at'] as String).toLocal()}\nImpressions: ${item['impressions'] ?? 0} · Views: ${item['views'] ?? 0} · Enquiries: ${item['enquiries'] ?? 0}'),
        )]);
      }),
    ]),
  );
}
