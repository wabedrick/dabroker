import 'package:broker_app/core/providers/app_providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'billing_history_screen.dart';
import 'listing_selection_screen.dart';

class SubscriptionsScreen extends ConsumerStatefulWidget {
  const SubscriptionsScreen({super.key});
  @override
  ConsumerState<SubscriptionsScreen> createState() => _SubscriptionsScreenState();
}

class _SubscriptionsScreenState extends ConsumerState<SubscriptionsScreen> {
  late Future<List<dynamic>> _history;
  bool _busy = false;
  @override
  void initState() { super.initState(); _history = _load(); }

  Future<List<dynamic>> _load() async {
    final response = await ref.read(dioClientProvider).dio.get('/marketplace/subscriptions');
    return response.data['data'] as List<dynamic>;
  }

  Future<void> _cancel(String id) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(dioClientProvider).dio.post('/marketplace/subscriptions/$id/cancel');
      if (mounted) setState(() { _history = _load(); });
    } on DioException catch (error) {
      if (!mounted) return;
      final data = error.response?.data;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        data is Map && data['message'] is String ? data['message'] as String : 'Could not cancel. Retry.')));
    } finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('My subscriptions')),
    body: FutureBuilder<List<dynamic>>(
      future: _history,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return Center(child: TextButton(
          onPressed: () => setState(() { _history = _load(); }), child: const Text('Could not load subscriptions. Retry')));
        final history = snapshot.data ?? [];
        return ListView(padding: const EdgeInsets.all(16), children: [
          TextButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BillingHistoryScreen())), child: const Text('Billing history and receipts')),
          const Text('Trials are free and never renew automatically. Cancelling preserves access until the end of the granted period.'),
          if (history.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('No subscriptions yet.')),
          for (final item in history) Card(child: ListTile(
            title: Text(item['plan_name'] as String),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ListingSelectionScreen(country: item['country_code'] as String, organization: item['organization']?['public_id'] as String?))),
            subtitle: Text('${item['country_code']} · ${item['status']}\nAccess through ${DateTime.parse(item['grace_ends_at'] as String).toLocal()}${item['cancelled_at'] != null ? '\nCancelled' : ''}'),
            trailing: item['cancelled_at'] == null && ['pending', 'trialing', 'active'].contains(item['status']) ? TextButton(
              onPressed: _busy ? null : () => _cancel(item['public_id'] as String), child: const Text('Cancel')) : null,
          )),
        ]);
      },
    ),
  );
}
