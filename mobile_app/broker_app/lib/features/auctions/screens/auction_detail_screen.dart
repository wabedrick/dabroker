import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../auth/providers/auth_provider.dart';
import '../../auth/screens/login_screen.dart';
import '../../properties/screens/property_detail_screen.dart';
import '../models/auction.dart';
import '../providers/auction_providers.dart';

class AuctionDetailScreen extends ConsumerStatefulWidget {
  final String auctionPublicId;

  const AuctionDetailScreen({super.key, required this.auctionPublicId});

  @override
  ConsumerState<AuctionDetailScreen> createState() => _AuctionDetailScreenState();
}

class _AuctionDetailScreenState extends ConsumerState<AuctionDetailScreen> {
  Timer? _countdownTimer;
  Duration _remaining = Duration.zero;

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _initTimer(Auction auction) {
    _countdownTimer?.cancel();
    _remaining = auction.timeRemaining;
    if (auction.isLive || auction.isUpcoming) {
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        final d = auction.timeRemaining;
        setState(() {
          _remaining = d;
        });
        if (d <= Duration.zero) {
          _countdownTimer?.cancel();
        }
      });
    }
  }

  String _formatDuration(Duration d) {
    if (d <= Duration.zero) return 'Ended';
    final days = d.inDays;
    final hours = d.inHours % 24;
    final minutes = d.inMinutes % 60;
    final seconds = d.inSeconds % 60;

    if (days > 0) {
      return '${days}d ${hours}h ${minutes}m ${seconds}s';
    }
    final hStr = hours.toString().padLeft(2, '0');
    final mStr = minutes.toString().padLeft(2, '0');
    final sStr = seconds.toString().padLeft(2, '0');
    return '$hStr:$mStr:$sStr';
  }

  void _openBidBottomSheet(BuildContext context, Auction auction) {
    final authState = ref.read(authStateProvider);
    if (!authState.isAuthenticated) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Please sign in to place a bid on this auction.'),
          action: SnackBarAction(
            label: 'Sign In',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const LoginScreen()),
              );
            },
          ),
        ),
      );
      return;
    }

    // Check if user is the seller
    if (authState.user?.id == auction.sellerId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sellers cannot place bids on their own listings.'),
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PlaceBidBottomSheet(auction: auction),
    );
  }

  @override
  Widget build(BuildContext context) {
    final asyncAuction = ref.watch(auctionDetailProvider(widget.auctionPublicId));
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return asyncAuction.when(
      loading: () => Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => Scaffold(
        appBar: AppBar(),
        body: Center(
          child: AppErrorView(
            error: err.toString(),
            onRetry: () => ref.refresh(auctionDetailProvider(widget.auctionPublicId)),
          ),
        ),
      ),
      data: (auction) {
        if (_countdownTimer == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _initTimer(auction);
          });
        }

        final property = auction.property;
        final isLive = auction.isLive && _remaining > Duration.zero;
        final isUpcoming = auction.isUpcoming && _remaining > Duration.zero;
        final currency = auction.currency;
        final effectivePrice = auction.currentEffectivePrice;

        final firstImage = (property?.gallery != null && property!.gallery!.isNotEmpty)
            ? property.gallery!.first.url ?? property.gallery!.first.previewUrl
            : null;

        return Scaffold(
          body: CustomScrollView(
            slivers: [
              // Hero AppBar
              SliverAppBar(
                expandedHeight: 280,
                pinned: true,
                flexibleSpace: FlexibleSpaceBar(
                  background: Stack(
                    fit: StackFit.expand,
                    children: [
                      firstImage != null
                          ? CachedNetworkImage(
                              imageUrl: firstImage,
                              fit: BoxFit.cover,
                              placeholder: (_, __) => Container(color: colorScheme.surfaceContainerHighest),
                              errorWidget: (_, __, ___) => Container(
                                color: colorScheme.surfaceContainerHighest,
                                child: const Center(child: Text('🔨', style: TextStyle(fontSize: 64))),
                              ),
                            )
                          : Container(
                              color: colorScheme.surfaceContainerHighest,
                              child: const Center(child: Text('🔨', style: TextStyle(fontSize: 64))),
                            ),
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withAlpha(120),
                                Colors.transparent,
                                Colors.black.withAlpha(200),
                              ],
                              stops: const [0.0, 0.4, 1.0],
                            ),
                          ),
                        ),
                      ),
                      // Countdown ticker bar at bottom of hero
                      Positioned(
                        left: 16,
                        right: 16,
                        bottom: 16,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          decoration: BoxDecoration(
                            color: isLive ? colorScheme.error : Colors.black.withAlpha(200),
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withAlpha(80),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    isLive
                                        ? Icons.local_fire_department_rounded
                                        : isUpcoming
                                            ? Icons.hourglass_top_rounded
                                            : Icons.flag_rounded,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    isLive
                                        ? 'AUCTION CLOSES IN:'
                                        : isUpcoming
                                            ? 'AUCTION STARTS IN:'
                                            : 'AUCTION ENDED',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                _formatDuration(_remaining),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 16,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Auction Content Body
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    // Title & Property Link
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                property?.title ?? 'Auction Listing #${auction.id}',
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              if (property?.address != null) ...[
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.location_on_outlined,
                                      size: 16,
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        property!.address!,
                                        style: theme.textTheme.bodyMedium?.copyWith(
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (property != null)
                          OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => PropertyDetailScreen(
                                    propertyId: property.id,
                                    initialProperty: property,
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.open_in_new_rounded, size: 16),
                            label: const Text('Listing'),
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                            ),
                          ),
                      ],
                    ),

                    const SizedBox(height: 20),

                    // Price & Bid Stats Grid
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest.withAlpha(120),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: colorScheme.outlineVariant),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'STARTING PRICE',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: colorScheme.onSurfaceVariant,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    formatMoney(auction.startingPrice, currency, fractionDigits: 0),
                                    style: theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    'CURRENT HIGHEST BID',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: colorScheme.primary,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    formatMoney(effectivePrice, currency, fractionDigits: 0),
                                    style: theme.textTheme.headlineSmall?.copyWith(
                                      fontWeight: FontWeight.w900,
                                      color: colorScheme.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          const Divider(height: 1),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.people_outline_rounded, size: 16),
                                  const SizedBox(width: 6),
                                  Text(
                                    '${auction.bids.length} total bids placed',
                                    style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                              Text(
                                'Min next: ${formatMoney(auction.minimumNextBid, currency, fractionDigits: 0)}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),

                    // Bid History Section
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Bid History',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.sync_rounded, size: 20),
                          tooltip: 'Refresh Bids',
                          onPressed: () {
                            ref.invalidate(auctionDetailProvider(widget.auctionPublicId));
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    if (auction.bids.isEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest.withAlpha(60),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Center(
                          child: Column(
                            children: [
                              Icon(Icons.gavel_rounded, size: 36, color: colorScheme.outline),
                              const SizedBox(height: 8),
                              Text(
                                'No bids placed yet',
                                style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Be the first to bid on this property!',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: auction.bids.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final bid = auction.bids[index];
                          final isHighest = index == 0;
                          final dateStr = DateFormat('MMM d, h:mm a').format(bid.createdAt);

                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            decoration: BoxDecoration(
                              color: isHighest
                                  ? colorScheme.primaryContainer.withAlpha(80)
                                  : colorScheme.surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isHighest
                                    ? colorScheme.primary.withAlpha(120)
                                    : colorScheme.outlineVariant,
                              ),
                            ),
                            child: Row(
                              children: [
                                if (isHighest)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    margin: const EdgeInsets.only(right: 12),
                                    decoration: BoxDecoration(
                                      color: colorScheme.primary,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      'TOP',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        bid.user?.name ?? 'Anonymous Bidder',
                                        style: theme.textTheme.bodyMedium?.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        dateStr,
                                        style: theme.textTheme.bodySmall?.copyWith(
                                          color: colorScheme.onSurfaceVariant,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  formatMoney(bid.amount, currency, fractionDigits: 0),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: isHighest ? colorScheme.primary : colorScheme.onSurface,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),

                    const SizedBox(height: 100), // Spacing for bottom bar
                  ]),
                ),
              ),
            ],
          ),
          bottomNavigationBar: Container(
            padding: const EdgeInsets.all(16).copyWith(
              bottom: 16 + MediaQuery.of(context).padding.bottom,
            ),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(20),
                  blurRadius: 10,
                  offset: const Offset(0, -3),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Minimum Next Bid',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        formatMoney(auction.minimumNextBid, currency, fractionDigits: 0),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                          color: colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: isLive ? () => _openBidBottomSheet(context, auction) : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colorScheme.primary,
                    foregroundColor: colorScheme.onPrimary,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.gavel_rounded),
                  label: Text(
                    isLive
                        ? 'Place Bid'
                        : isUpcoming
                            ? 'Starting Soon'
                            : 'Auction Closed',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PlaceBidBottomSheet extends ConsumerStatefulWidget {
  final Auction auction;

  const _PlaceBidBottomSheet({required this.auction});

  @override
  ConsumerState<_PlaceBidBottomSheet> createState() => _PlaceBidBottomSheetState();
}

class _PlaceBidBottomSheetState extends ConsumerState<_PlaceBidBottomSheet> {
  late TextEditingController _amountController;
  double? _selectedAmount;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _selectedAmount = widget.auction.minimumNextBid;
    _amountController = TextEditingController(text: _selectedAmount!.toInt().toString());
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  void _setAmount(double amount) {
    setState(() {
      _selectedAmount = amount;
      _amountController.text = amount.toInt().toString();
      _validationError = null;
    });
  }

  Future<void> _submit() async {
    final amount = double.tryParse(_amountController.text.trim());
    final minRequired = widget.auction.minimumNextBid;

    if (amount == null || amount < minRequired) {
      setState(() {
        _validationError =
            'Bid must be at least ${formatMoney(minRequired, widget.auction.currency, fractionDigits: 0)}';
      });
      return;
    }

    HapticFeedback.heavyImpact();

    final success = await ref.read(bidSubmissionProvider.notifier).submitBid(
          widget.auction.publicId,
          amount,
        );

    if (!mounted) return;

    if (success) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Theme.of(context).colorScheme.primary,
          content: Row(
            children: [
              const Icon(Icons.check_circle_outline, color: Colors.white),
              const SizedBox(width: 8),
              Text(
                'Bid of ${formatMoney(amount, widget.auction.currency, fractionDigits: 0)} placed successfully!',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      );
    } else {
      final err = ref.read(bidSubmissionProvider).error ?? 'Failed to place bid';
      setState(() {
        _validationError = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final currency = widget.auction.currency;
    final minBid = widget.auction.minimumNextBid;
    final isSubmitting = ref.watch(bidSubmissionProvider).isSubmitting;

    final isUgx = currency.toUpperCase() == 'UGX';
    final increment1 = isUgx ? 500000.0 : 100.0;
    final increment2 = isUgx ? 1000000.0 : 500.0;
    final increment3 = isUgx ? 5000000.0 : 1000.0;

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Place Your Bid',
                style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Minimum required bid: ${formatMoney(minBid, currency, fractionDigits: 0)}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),

          // Quick Increment Chips
          Wrap(
            spacing: 8,
            children: [
              ActionChip(
                label: Text('+${formatMoney(increment1, currency, fractionDigits: 0)}'),
                onPressed: () => _setAmount(minBid + increment1),
              ),
              ActionChip(
                label: Text('+${formatMoney(increment2, currency, fractionDigits: 0)}'),
                onPressed: () => _setAmount(minBid + increment2),
              ),
              ActionChip(
                label: Text('+${formatMoney(increment3, currency, fractionDigits: 0)}'),
                onPressed: () => _setAmount(minBid + increment3),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Custom Input Field
          TextField(
            controller: _amountController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: 'Bid Amount ($currency)',
              prefixText: '$currency ',
              errorText: _validationError,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onChanged: (val) {
              setState(() {
                _validationError = null;
              });
            },
          ),

          const SizedBox(height: 24),

          // Submit Button
          SizedBox(
            height: 52,
            child: ElevatedButton(
              onPressed: isSubmitting ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: colorScheme.primary,
                foregroundColor: colorScheme.onPrimary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: isSubmitting
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text(
                      'Confirm & Place Bid',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
