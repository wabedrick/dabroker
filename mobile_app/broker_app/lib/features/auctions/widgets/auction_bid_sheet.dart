import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/auction.dart';
import '../providers/auction_providers.dart';
import 'auction_card.dart';

class AuctionBidSheet extends ConsumerStatefulWidget {
  const AuctionBidSheet({super.key, required this.auction});
  final Auction auction;
  @override
  ConsumerState<AuctionBidSheet> createState() => _AuctionBidSheetState();
}

class _AuctionBidSheetState extends ConsumerState<AuctionBidSheet> {
  late double _minimum = widget.auction.minimumNextBid;
  late final _amount = TextEditingController(text: _minimum.toStringAsFixed(2));
  String? _error;
  bool get _valid {
    final value = double.tryParse(_amount.text);
    return RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(_amount.text) &&
        value != null &&
        value.isFinite &&
        value >= _minimum &&
        value <= 9999999999999.99;
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_valid || ref.read(bidSubmissionProvider).isSubmitting) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final amount = double.parse(_amount.text);
    final success = await ref
        .read(bidSubmissionProvider.notifier)
        .submitBid(widget.auction.publicId, amount);
    if (!mounted) return;
    if (success) {
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Bid of ${auctionMoney(amount, widget.auction.currency)} accepted.',
          ),
        ),
      );
    } else {
      final result = ref.read(bidSubmissionProvider);
      setState(() {
        if (result.minimumNextBid != null && result.minimumNextBid! > _minimum)
          _minimum = result.minimumNextBid!;
        _error = result.error ?? 'Could not place your bid. Please retry.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(bidSubmissionProvider).isSubmitting;
    return PopScope(
      canPop: !busy,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.viewInsetsOf(context).bottom + 24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Place a bid',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close bid form',
                    onPressed: busy ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Minimum next bid: ${auctionMoney(_minimum, widget.auction.currency)}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _amount,
                enabled: !busy,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Your bid (${widget.auction.currency})',
                  helperText: 'Enter an amount with up to two decimal places.',
                  errorText: _error,
                ),
                onChanged: (_) => setState(() => _error = null),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final increment in [
                    0.0,
                    widget.auction.bidIncrement,
                    widget.auction.bidIncrement * 5,
                  ])
                    ActionChip(
                      label: Text(
                        increment == 0
                            ? 'Use minimum'
                            : '+ ${auctionMoney(increment, widget.auction.currency)}',
                      ),
                      onPressed: busy
                          ? null
                          : () => setState(() {
                              _amount.text = (_minimum + increment)
                                  .toStringAsFixed(2);
                              _error = null;
                            }),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: busy || !_valid ? null : _submit,
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                child: Text(busy ? 'Submitting bid…' : 'Confirm bid'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
