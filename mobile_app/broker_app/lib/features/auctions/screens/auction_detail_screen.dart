import 'dart:async';
import 'package:broker_app/core/utils/image_helper.dart';
import 'package:broker_app/core/widgets/listing_detail_gallery.dart';
import 'package:broker_app/core/widgets/listing_detail_widgets.dart';
import 'package:broker_app/core/widgets/saved_listing_button.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/auth/screens/login_screen.dart';
import 'package:broker_app/features/properties/screens/property_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../models/auction.dart';
import '../providers/auction_providers.dart';
import '../widgets/auction_card.dart';
import '../widgets/auction_bid_sheet.dart';

class AuctionDetailScreen extends ConsumerStatefulWidget {
  const AuctionDetailScreen({super.key, required this.auctionPublicId});
  final String auctionPublicId;
  @override
  ConsumerState<AuctionDetailScreen> createState() =>
      _AuctionDetailScreenState();
}

class _AuctionDetailScreenState extends ConsumerState<AuctionDetailScreen>
    with WidgetsBindingObserver {
  Timer? _clock, _refresh;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) setState(() {});
    });
    _refresh = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted &&
          ModalRoute.of(context)?.isCurrent == true &&
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused)
        _reload();
    });
  }

  void _reload() =>
      ref.invalidate(auctionDetailProvider(widget.auctionPublicId));
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reload();
  }

  @override
  void dispose() {
    _clock?.cancel();
    _refresh?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _bid(Auction auction) {
    final user = ref.read(authStateProvider).user;
    if (user == null) {
      Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const LoginScreen()));
      return;
    }
    if (user.id == auction.sellerId || !auction.isLive) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: false,
      enableDrag: false,
      builder: (_) => AuctionBidSheet(auction: auction),
    );
  }

  String _remaining(Duration value) {
    if (value <= Duration.zero) return 'Time elapsed';
    return '${value.inDays > 0 ? '${value.inDays}d ' : ''}${value.inHours % 24}h ${value.inMinutes % 60}m ${value.inSeconds % 60}s';
  }

  @override
  Widget build(BuildContext context) => ref
      .watch(auctionDetailProvider(widget.auctionPublicId))
      .when(
        loading: () => Scaffold(
          appBar: AppBar(title: const Text('Auction details')),
          body: const Center(child: CircularProgressIndicator()),
        ),
        error: (_, __) => Scaffold(
          appBar: AppBar(title: const Text('Auction details')),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off_outlined, size: 40),
                  const SizedBox(height: 16),
                  const Text('Could not load this auction.'),
                  TextButton(onPressed: _reload, child: const Text('Retry')),
                ],
              ),
            ),
          ),
        ),
        data: (auction) {
          final property = auction.property;
          final user = ref.watch(authStateProvider).user;
          final seller = user?.id == auction.sellerId;
          final date = DateFormat('MMM d, y · HH:mm');
          return Scaffold(
            appBar: AppBar(
              title: const Text('Auction details'),
              actions: [
                if (property != null)
                  SavedListingButton(
                    kind: 'properties',
                    id: property.id,
                    initialValue: property.isFavorited == true,
                  ),
                IconButton(
                  tooltip: 'Refresh auction',
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            body: RefreshIndicator(
              onRefresh: () => ref.refresh(
                auctionDetailProvider(widget.auctionPublicId).future,
              ),
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 800),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ListingDetailGallery(
                          heroTag: 'auction_image_${auction.publicId}',
                          images:
                              property?.gallery
                                  ?.map(
                                    (image) => ImageHelper.fixUrl(
                                      image.url ?? image.previewUrl ?? '',
                                    ),
                                  )
                                  .where((url) => url.isNotEmpty)
                                  .toList() ??
                              [],
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ListingDetailHeader(
                                title: property?.title ?? 'Property auction',
                                category: '${auctionStatus(auction)} auction',
                                location: [property?.city, property?.state]
                                    .whereType<String>()
                                    .where((value) => value.isNotEmpty)
                                    .toSet()
                                    .join(', '),
                                price: auctionMoney(
                                  auction.currentEffectivePrice,
                                  auction.currency,
                                ),
                                caption: auction.totalBids == 0
                                    ? 'Starting bid'
                                    : 'Highest bid',
                              ),
                              ListingDetailSection(
                                title: 'Auction schedule',
                                child: ListingDetailFacts(
                                  facts: [
                                    (
                                      label: 'Starts',
                                      value: date.format(auction.startTime),
                                    ),
                                    (
                                      label: 'Ends',
                                      value: date.format(auction.endTime),
                                    ),
                                    if (!auction.isEnded)
                                      (
                                        label: auction.isUpcoming
                                            ? 'Starts in'
                                            : 'Time remaining',
                                        value: _remaining(
                                          auction.timeRemaining,
                                        ),
                                      ),
                                    (
                                      label: 'Bids placed',
                                      value: '${auction.totalBids}',
                                    ),
                                    if (auction.isLive)
                                      (
                                        label: 'Minimum next bid',
                                        value: auctionMoney(
                                          auction.minimumNextBid,
                                          auction.currency,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (property?.description?.isNotEmpty == true)
                                ListingDetailSection(
                                  title: 'About this property',
                                  child: Text(
                                    property!.description!,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodyLarge,
                                  ),
                                ),
                              if (property != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 20),
                                  child: OutlinedButton.icon(
                                    onPressed: () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => PropertyDetailScreen(
                                          propertyId: property.id,
                                          initialProperty: property,
                                        ),
                                      ),
                                    ),
                                    icon: const Icon(Icons.home_work_outlined),
                                    label: const Text('View full property'),
                                  ),
                                ),
                              ListingDetailSection(
                                title: 'Bid history',
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (auction.bids.isEmpty)
                                      const Text('No bids yet.'),
                                    if (auction.totalBids > auction.bids.length)
                                      const Text(
                                        'Showing the most recent 50 bids.',
                                      ),
                                    for (final bid in auction.bids)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 12,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              auctionMoney(
                                                bid.amount,
                                                auction.currency,
                                              ),
                                              style: Theme.of(
                                                context,
                                              ).textTheme.titleMedium,
                                            ),
                                            const SizedBox(height: 4),
                                            Text(date.format(bid.createdAt)),
                                            const Divider(),
                                          ],
                                        ),
                                      ),
                                    const SizedBox(height: 8),
                                    const Text(
                                      'Bidder identities are private.',
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            bottomNavigationBar: SafeArea(
              top: false,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  border: Border(
                    top: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * .4,
                    ),
                    child: SingleChildScrollView(
                      primary: false,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            seller
                                ? 'Your auction'
                                : auction.isLive
                                ? 'Next bid from ${auctionMoney(auction.minimumNextBid, auction.currency)}'
                                : auctionStatus(auction),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: auction.isLive && !seller
                                ? () => _bid(auction)
                                : null,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(48, 48),
                            ),
                            child: Text(
                              seller
                                  ? 'Owners cannot bid'
                                  : auction.isUpcoming
                                  ? 'Bidding opens at the start time'
                                  : auction.isEnded
                                  ? 'Auction ended'
                                  : user == null
                                  ? 'Sign in to bid'
                                  : 'Place bid',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
}
