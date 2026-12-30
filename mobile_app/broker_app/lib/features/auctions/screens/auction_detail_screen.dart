import 'package:go_router/go_router.dart';
import 'package:broker_app/app/routes.dart';
import 'dart:async';
import 'package:broker_app/core/utils/image_helper.dart';
import 'package:broker_app/core/widgets/listing_detail_gallery.dart';
import 'package:broker_app/core/widgets/listing_detail_widgets.dart';
import 'package:broker_app/features/safety/models/report_subject.dart';
import 'package:broker_app/features/safety/widgets/report_sheet.dart';
import 'package:broker_app/features/saved_listings/widgets/saved_listing_button.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/auth/screens/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/auction.dart';
import '../models/auction_moment.dart';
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
  Timer? _refresh;
  bool _foreground = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startRefresh();
  }

  void _startRefresh() {
    _refresh?.cancel();
    _refresh = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted && _foreground && ModalRoute.of(context)?.isCurrent == true) {
        _reload();
      }
    });
  }

  Future<void> _reload() => ref
      .read(auctionDetailProvider(widget.auctionPublicId).notifier)
      .refresh();
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _refresh?.cancel();
    if (_foreground) {
      ref.invalidate(auctionTimesProvider);
      ref.invalidate(auctionBidRowsProvider);
      if (ModalRoute.of(context)?.isCurrent == true) _reload();
      _startRefresh();
    }
  }

  @override
  void dispose() {
    _refresh?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _bid(Auction auction) async {
    final userId = ref.read(authStateProvider).user?.id;
    if (userId == null) {
      Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const LoginScreen()));
      return;
    }
    if (userId == auction.sellerId) return;
    if (auction.needsIdentityToBid) {
      await context.push(AppRoutes.verification());
      if (mounted) await _reload();
      return;
    }
    if (!auction.isLive) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: false,
      enableDrag: false,
      builder: (_) => AuctionBidSheet(auction: auction),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(auctionDetailProvider(widget.auctionPublicId));
    final auction = state.auction;
    if (auction == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Auction details')),
        body: state.loading
            ? const Center(child: CircularProgressIndicator())
            : Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.cloud_off_outlined, size: 40),
                      const SizedBox(height: 16),
                      const Text('Could not load this auction.'),
                      TextButton(
                        onPressed: _reload,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
      );
    }
    final property = auction.property;
    final rows = ref.watch(auctionBidRowsProvider(auction));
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
          if (property != null &&
              ref.watch(authStateProvider.select((s) => s.user?.id)) !=
                  auction.sellerId)
            IconButton(
              tooltip: 'Report this auction',
              onPressed: () => reportContent(
                context,
                ref,
                ReportSubject.property(property.id),
              ),
              icon: const Icon(Icons.flag_outlined),
            ),
          IconButton(
            tooltip: 'Refresh auction',
            onPressed: state.refreshing ? null : _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                if (state.refreshing)
                  const SliverToBoxAdapter(child: LinearProgressIndicator()),
                if (state.error != null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          const Text(
                            'Could not refresh. Your last auction update is still shown.',
                          ),
                          TextButton(
                            onPressed: _reload,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: ListingDetailGallery(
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
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _AuctionOverview(auction: auction),
                        if (property?.description?.isNotEmpty == true)
                          ListingDetailSection(
                            title: 'About this property',
                            child: Text(property!.description!),
                          ),
                        if (property != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 20),
                            child: OutlinedButton.icon(
                              onPressed: () => context.push(
                                AppRoutes.property(property.id),
                                extra: property,
                              ),
                              icon: const Icon(Icons.home_work_outlined),
                              label: const Text('View full property'),
                            ),
                          ),
                        const SizedBox(height: 24),
                        Text(
                          'Bid history',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 12),
                        if (rows.isEmpty) const Text('No bids yet.'),
                        if (auction.totalBids > rows.length)
                          const Text('Showing the most recent 50 bids.'),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverList.builder(
                    itemCount: rows.length,
                    itemBuilder: (_, index) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            rows[index].amount,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(rows[index].time),
                          const Divider(),
                        ],
                      ),
                    ),
                  ),
                ),
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(20, 12, 20, 32),
                    child: Text('Bidder identities are private.'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: _AuctionBidAction(
        auction: auction,
        onBid: () => _bid(auction),
      ),
    );
  }
}

class _AuctionOverview extends ConsumerWidget {
  const _AuctionOverview({required this.auction});
  final Auction auction;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final moment = ref.watch(
      ModalRoute.of(context)?.isCurrent == true
          ? auctionMomentProvider(auction)
          : pausedAuctionMomentProvider(auction),
    );
    final schedule = ref.watch(auctionTimesProvider(auction));
    final property = auction.property;
    final outcome =
        moment.ended &&
            !const {
              'completed',
              'unsold',
              'cancelled',
              'ended',
            }.contains(auction.status)
        ? 'Bidding has closed. Refresh for the final result.'
        : auctionViewerMessage(auction.viewerBidStatus);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListingDetailHeader(
          title: property?.title ?? 'Property auction',
          category:
              '${moment.live
                  ? 'Live'
                  : moment.upcoming
                  ? 'Upcoming'
                  : auctionStatus(auction)} auction',
          location: [
            property?.city,
            property?.state,
          ].whereType<String>().where((s) => s.isNotEmpty).toSet().join(', '),
          price: auctionMoney(auction.currentEffectivePrice, auction.currency),
          caption: auction.totalBids == 0 ? 'Starting bid' : 'Highest bid',
        ),
        if (outcome != null)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
              outcome,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        if (auction.status == 'unsold' && outcome == null)
          const Padding(
            padding: EdgeInsets.only(top: 16),
            child: Text('The auction ended without a winning bid.'),
          ),
        ListingDetailSection(
          title: 'Auction schedule',
          child: ListingDetailFacts(
            facts: [
              (label: 'Starts', value: schedule.start),
              (label: 'Ends', value: schedule.end),
              (label: 'Time zone', value: 'Your device’s local time zone'),
              if (!moment.ended)
                (
                  label: moment.upcoming ? 'Starts in' : 'Time remaining',
                  value: moment.countdown,
                ),
              (label: 'Bids placed', value: '${auction.totalBids}'),
              if (moment.live)
                (
                  label: 'Minimum next bid',
                  value: auctionMoney(auction.minimumNextBid, auction.currency),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AuctionBidAction extends ConsumerWidget {
  const _AuctionBidAction({required this.auction, required this.onBid});
  final Auction auction;
  final VoidCallback onBid;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(authStateProvider.select((s) => s.user?.id));
    final seller = userId == auction.sellerId;
    final verify = userId != null && !seller && auction.needsIdentityToBid;
    final moment = ref.watch(
      ModalRoute.of(context)?.isCurrent == true
          ? auctionMomentProvider(auction)
          : pausedAuctionMomentProvider(auction),
    );
    return SafeArea(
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
                        : moment.live
                        ? 'Next bid from ${auctionMoney(auction.minimumNextBid, auction.currency)}'
                        : moment.upcoming
                        ? 'Upcoming auction'
                        : 'Bidding closed',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (verify && !moment.ended)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'Only verified people can bid. Send your identity documents once, and bid after our staff approve them.',
                      ),
                    ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed:
                        !seller && (moment.live || (verify && moment.upcoming))
                        ? onBid
                        : null,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    child: Text(
                      seller
                          ? 'Owners cannot bid'
                          : moment.ended
                          ? 'Auction ended'
                          : verify
                          ? 'Verify your identity'
                          : moment.upcoming
                          ? 'Bidding opens at the start time'
                          : userId == null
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
    );
  }
}
