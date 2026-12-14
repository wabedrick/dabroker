import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

String formatMarketplaceMoney(Map<String, dynamic> item, String field) {
  final amount = item[field] as int? ?? 0;
  final decimals = item['currency_decimals'] as int?;
  if (decimals == null) return '${item['currency']} $amount minor units';
  final digits = amount.toString().padLeft(decimals + 1, '0');
  return '${item['currency']} ${decimals == 0 ? digits : '${digits.substring(0, digits.length - decimals)}.${digits.substring(digits.length - decimals)}'}';
}

class BillingHistoryScreen extends ConsumerStatefulWidget {
  const BillingHistoryScreen({super.key});
  @override
  ConsumerState<BillingHistoryScreen> createState() => _BillingHistoryState();
}

class _BillingHistoryState extends ConsumerState<BillingHistoryScreen> {
  late Future<Map<String, dynamic>> _history;
  int _page = 1;
  @override
  void initState() {
    super.initState();
    _history = _load();
  }

  Future<Map<String, dynamic>> _load() async {
    final response = await ref
        .read(dioClientProvider)
        .dio
        .get('/marketplace/payments', queryParameters: {'page': _page});
    return Map<String, dynamic>.from(response.data as Map);
  }

  void _refresh() => setState(() {
    _history = _load();
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Billing history'),
      actions: [
        IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
      ],
    ),
    body: FutureBuilder<Map<String, dynamic>>(
      future: _history,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting)
          return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError)
          return Center(
            child: AppNotice.error(
              message: "Could not load billing.",
              actionLabel: 'Retry',
              onAction: _refresh,
            ),
          );
        final data = snapshot.data!;
        final items = data['data'] as List;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (items.isEmpty) const Text('No payment records yet.'),
            for (final item in items)
              ListTile(
                title: Text('${item['purpose']} · ${item['status']}'),
                subtitle: Text(
                  '${['mock', 'marzpay_sandbox'].contains(item['provider']) ? 'DEVELOPMENT TEST — no real charge\n' : ''}${formatMarketplaceMoney(Map<String, dynamic>.from(item as Map), 'amount_minor')}\nReference: ${item['public_id']}',
                ),
                onTap: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          _ReceiptScreen(id: item['public_id'] as String),
                    ),
                  );
                  if (mounted) _refresh();
                },
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                  onPressed: _page < (data['last_page'] as int? ?? 1)
                      ? () {
                          _page++;
                          _refresh();
                        }
                      : null,
                  child: const Text('Next'),
                ),
              ],
            ),
          ],
        );
      },
    ),
  );
}

class _ReceiptScreen extends ConsumerStatefulWidget {
  const _ReceiptScreen({required this.id});
  final String id;
  @override
  ConsumerState<_ReceiptScreen> createState() => _ReceiptState();
}

class _ReceiptState extends ConsumerState<_ReceiptScreen> {
  late Future<Map<String, dynamic>> _receipt;
  bool _busy = false;
  Future<void> _cancel() async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel pending checkout?'),
        content: const Text(
          'This will close the development checkout. No payment has been collected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep checkout'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancel checkout'),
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
          .post('/marketplace/payments/${widget.id}/cancel');
      if (mounted)
        setState(() {
          _receipt = _load();
        });
    } on DioException catch (error) {
      if (!mounted) return;
      final data = error.response?.data;
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.error(
          content: Text(
            data is Map && data['message'] is String
                ? data['message'] as String
                : 'Could not cancel checkout. Refresh and retry.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _receipt = _load();
  }

  Future<Map<String, dynamic>> _load() async {
    final response = await ref
        .read(dioClientProvider)
        .dio
        .get('/marketplace/payments/${widget.id}');
    return Map<String, dynamic>.from(response.data['data'] as Map);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Payment record'),
      actions: [
        IconButton(
          onPressed: _busy
              ? null
              : () => setState(() {
                  _receipt = _load();
                }),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder<Map<String, dynamic>>(
      future: _receipt,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting)
          return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError)
          return AppNotice.error(
            message: "Could not load receipt.",
            actionLabel: 'Retry',
            onAction: () => setState(() {
              _receipt = _load();
            }),
          );
        final item = snapshot.data!;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (item['sandbox'] == true)
              const Text(
                'DEVELOPMENT TEST — no real payment. This is not a tax invoice.',
              ),
            SelectableText(
              'Reference: ${item['public_id']}\nStatus: ${item['status']}\nAmount: ${formatMarketplaceMoney(item, 'amount_minor')}\nRefunded: ${formatMarketplaceMoney(item, 'refunded_minor')}',
            ),
            if (item['status'] == 'pending')
              const Text(
                'Pending server confirmation. Refresh to check the latest status.',
              ),
            if (kDebugMode &&
                item['sandbox'] == true &&
                item['can_cancel'] != false &&
                item['status'] == 'pending')
              TextButton(
                onPressed: _busy ? null : _cancel,
                child: const Text('Cancel pending checkout'),
              ),
            if (_busy) const LinearProgressIndicator(),
            for (final refund in item['refunds'] as List? ?? [])
              ListTile(
                title: Text(
                  'Refund: ${formatMarketplaceMoney({...item, 'amount_minor': refund['amount_minor']}, 'amount_minor')}',
                ),
                subtitle: Text(refund['reason'] as String),
              ),
          ],
        );
      },
    ),
  );
}
