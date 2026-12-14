import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/auction.dart';
import '../models/auction_moment.dart';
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
  late final int? _actorId;
  String? _error;
  bool _accountChanged = false;
  @override
  void initState() {
    super.initState();
    _actorId = ref.read(authStateProvider).user?.id;
    ref.listenManual(authStateProvider.select((s) => s.user?.id), (_, current) {
      if (mounted && current != _actorId) {
        _amount.clear();
        setState(() => _accountChanged = true);
      }
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Auction get _latest =>
      ref.read(auctionDetailProvider(widget.auction.publicId)).auction ??
      widget.auction;
  double get _currentMinimum =>
      _latest.minimumNextBid > _minimum ? _latest.minimumNextBid : _minimum;
  bool get _valid {
    final value = parseAuctionBid(_amount.text);
    return !_accountChanged &&
        _actorId != null &&
        _actorId != _latest.sellerId &&
        value != null &&
        value >= _currentMinimum &&
        _latest.currency.toUpperCase() == widget.auction.currency.toUpperCase();
  }

  Future<void> _submit() async {
    if (!_valid || ref.read(bidSubmissionProvider).isSubmitting) return;
    final amount = parseAuctionBid(_amount.text)!;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final success = await ref
        .read(bidSubmissionProvider.notifier)
        .submitBid(
          widget.auction.publicId,
          amount,
          expectedCurrency: widget.auction.currency,
        );
    if (!mounted ||
        _accountChanged ||
        ref.read(authStateProvider).user?.id != _actorId) {
      return;
    }
    if (success) {
      navigator.pop();
      messenger.showAppSnackBar(
        AppSnackBar.success(
          content: Text(
            'Bid of ${auctionMoney(amount, widget.auction.currency)} accepted.',
          ),
        ),
      );
    } else {
      final result = ref.read(bidSubmissionProvider);
      setState(() {
        if (result.minimumNextBid != null &&
            result.minimumNextBid! > _minimum) {
          _minimum = result.minimumNextBid!;
        }
        _error = result.error ?? 'Could not place your bid. Please retry.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = ref.watch(bidSubmissionProvider);
    final busy = result.isSubmitting;
    final detail = ref.watch(auctionDetailProvider(widget.auction.publicId));
    final current = detail.auction ?? widget.auction;
    final outcome = auctionViewerMessage(current.viewerBidStatus);
    final parsed = parseAuctionBid(_amount.text);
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
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
              if (_accountChanged || _actorId == null)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    'Your account changed. Close this form and sign in with the account you want to use.',
                  ),
                )
              else ...[
                if (widget.auction.property != null)
                  Text(
                    widget.auction.property!.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                const SizedBox(height: 12),
                Text(
                  'Minimum next bid: ${auctionMoney(_currentMinimum, widget.auction.currency)}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (outcome != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(outcome),
                  ),
                if (result.deliveryUnconfirmed)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: AppNotice.warning(
                      message:
                          _error ??
                          result.error ??
                          'Refresh and check your bid status before submitting again.',
                    ),
                  ),
                if (current.currency.toUpperCase() !=
                    widget.auction.currency.toUpperCase())
                  const Text(
                    'The currency changed. Close this form and review the auction again.',
                  ),
                TextButton.icon(
                  onPressed: busy || detail.refreshing
                      ? null
                      : () => ref
                            .read(
                              auctionDetailProvider(
                                widget.auction.publicId,
                              ).notifier,
                            )
                            .refresh(),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Refresh auction status'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _amount,
                  enabled: !busy,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Your bid (${widget.auction.currency})',
                    helperText:
                        'Commas for thousands are optional. Use up to two decimals.',
                    errorText: result.deliveryUnconfirmed ? null : _error,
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
                      current.bidIncrement,
                      current.bidIncrement * 5,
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
                                _amount.text = (_currentMinimum + increment)
                                    .toStringAsFixed(2);
                                _error = null;
                              }),
                      ),
                  ],
                ),
                if (parsed != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(
                      'Your bid: ${auctionMoney(parsed, widget.auction.currency)}',
                    ),
                  ),
                const SizedBox(height: 24),
                Consumer(
                  builder: (context, ref, _) {
                    final timing = ref.watch(auctionMomentProvider(current));
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!timing.live)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              timing.upcoming
                                  ? 'Bidding has not opened yet.'
                                  : 'Bidding has closed. Refresh for the final result.',
                            ),
                          ),
                        FilledButton(
                          onPressed: busy || !_valid || !timing.live
                              ? null
                              : _submit,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(48, 48),
                          ),
                          child: Text(busy ? 'Submitting bid…' : 'Confirm bid'),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
