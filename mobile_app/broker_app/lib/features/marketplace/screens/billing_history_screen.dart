import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/billing_providers.dart';

class BillingHistoryScreen extends ConsumerStatefulWidget {
  const BillingHistoryScreen({super.key});
  @override
  ConsumerState<BillingHistoryScreen> createState() => _BillingHistoryState();
}

class _BillingHistoryState extends ConsumerState<BillingHistoryScreen> {
  final _route = Object();

  Future<void> _refresh() =>
      ref.read(billingHistoryProvider(_route).notifier).load();

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(billingHistoryProvider(_route));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Billing history'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: state.result.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: AppNotice.error(
            message: 'Could not load billing.',
            actionLabel: 'Retry',
            onAction: _refresh,
          ),
        ),
        data: (data) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (data.payments.isEmpty) const Text('No payment records yet.'),
            for (final item in data.payments)
              ListTile(
                title: Text('${item.purpose} · ${item.status}'),
                subtitle: Text(
                  '${item.isDevelopmentTest ? 'DEVELOPMENT TEST — no real charge\n' : ''}${item.amount.formatted}\nReference: ${item.id}',
                ),
                onTap: () async {
                  final controller = ref.read(
                    billingHistoryProvider(_route).notifier,
                  );
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => _ReceiptScreen(id: item.id),
                    ),
                  );
                  if (mounted && controller.mounted) await controller.load();
                },
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: state.page > 1
                      ? () => ref
                            .read(billingHistoryProvider(_route).notifier)
                            .load(page: state.page - 1)
                      : null,
                  child: const Text('Previous'),
                ),
                TextButton(
                  onPressed: state.page < data.lastPage
                      ? () => ref
                            .read(billingHistoryProvider(_route).notifier)
                            .load(page: state.page + 1)
                      : null,
                  child: const Text('Next'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ReceiptScreen extends ConsumerStatefulWidget {
  const _ReceiptScreen({required this.id});
  final String id;
  @override
  ConsumerState<_ReceiptScreen> createState() => _ReceiptState();
}

class _ReceiptState extends ConsumerState<_ReceiptScreen> {
  final _route = Object();
  BillingReceiptKey get _key => (route: _route, id: widget.id);

  Future<void> _refresh() =>
      ref.read(billingReceiptProvider(_key).notifier).load();

  Future<void> _cancel() async {
    final controller = ref.read(billingReceiptProvider(_key).notifier);
    if (!controller.canCancel) return;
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
    if (confirmed != true || !mounted || !controller.mounted) return;
    await controller.cancel();
  }

  @override
  Widget build(BuildContext context) {
    final provider = billingReceiptProvider(_key);
    final state = ref.watch(provider);
    ref.listen(provider.select((value) => value.commandError), (_, message) {
      if (message == null) return;
      ScaffoldMessenger.of(
        context,
      ).showAppSnackBar(AppSnackBar.error(content: Text(message)));
    });
    return Scaffold(
      appBar: AppBar(
        title: const Text('Payment record'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: state.busy ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: state.result.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => AppNotice.error(
          message: 'Could not load receipt.',
          actionLabel: 'Retry',
          onAction: _refresh,
        ),
        data: (receipt) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (receipt.sandbox)
              const Text(
                'DEVELOPMENT TEST — no real payment. This is not a tax invoice.',
              ),
            SelectableText(
              'Reference: ${receipt.payment.id}\nStatus: ${receipt.payment.status}\nAmount: ${receipt.payment.amount.formatted}\nRefunded: ${receipt.refunded.formatted}',
            ),
            if (receipt.payment.status == 'pending')
              const Text(
                'Pending server confirmation. Refresh to check the latest status.',
              ),
            if (ref.read(provider.notifier).showCancellation)
              TextButton(
                onPressed: state.busy ? null : _cancel,
                child: const Text('Cancel pending checkout'),
              ),
            if (state.busy) const LinearProgressIndicator(),
            for (final refund in receipt.refunds)
              ListTile(
                title: Text('Refund: ${refund.amount.formatted}'),
                subtitle: Text(refund.reason),
              ),
          ],
        ),
      ),
    );
  }
}
