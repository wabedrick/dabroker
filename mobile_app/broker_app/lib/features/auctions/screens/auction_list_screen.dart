import 'package:go_router/go_router.dart';
import 'package:broker_app/app/routes.dart';
import 'dart:async';
import 'package:broker_app/core/widgets/browse_controls.dart';
import 'package:broker_app/features/home/widgets/explore_switcher.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/auction_providers.dart';
import '../widgets/auction_card.dart';

class AuctionListScreen extends ConsumerStatefulWidget {
  const AuctionListScreen({super.key, this.propertyId});
  final String? propertyId;
  @override
  ConsumerState<AuctionListScreen> createState() => _AuctionListScreenState();
}

class _AuctionListScreenState extends ConsumerState<AuctionListScreen>
    with WidgetsBindingObserver {
  String _filter = 'all';
  Timer? _refreshTimer;
  AuctionQuery get _query => (status: _filter, propertyId: widget.propertyId);
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted &&
          TickerMode.of(context) &&
          ModalRoute.of(context)?.isCurrent == true &&
          (WidgetsBinding.instance.lifecycleState == null ||
              WidgetsBinding.instance.lifecycleState ==
                  AppLifecycleState.resumed)) {
        _automaticRefresh();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        TickerMode.of(context) &&
        ModalRoute.of(context)?.isCurrent == true) {
      setState(() {});
      _automaticRefresh();
    }
  }

  void _automaticRefresh() {
    final state = ref.read(auctionFeedProvider(_query));
    // Do not drop loaded pages or interrupt a visitor browsing older auctions.
    if (state.page <= 1 && !state.isLoading && !state.isRefreshing) _refresh();
  }

  Future<void> _refresh() => ref
      .read(auctionFeedProvider(_query).notifier)
      .loadAuctions(isRefresh: true);
  @override
  void dispose() {
    _refreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(auctionFeedProvider(_query));
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: widget.propertyId == null ? 64 : null,
        title: Text(
          widget.propertyId == null ? 'Explore' : 'Property auctions',
        ),
        bottom: widget.propertyId == null
            ? const ExploreSwitcher(current: AppRoutes.auctions)
            : null,
        actions: [
          IconButton(
            tooltip: 'Refresh auctions',
            onPressed: state.isRefreshing ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPersistentHeader(
              pinned: true,
              delegate: BrowsePinnedFilters(
                height:
                    58 +
                    (MediaQuery.textScalerOf(context).scale(14) - 14).clamp(
                      0,
                      24,
                    ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      for (final filter in const {
                        'all': (label: 'All', icon: Icons.apps),
                        'live': (label: 'Live', icon: Icons.gavel),
                        'upcoming': (label: 'Upcoming', icon: Icons.schedule),
                        'ended': (label: 'Ended', icon: Icons.history),
                      }.entries)
                        BrowseFilterChip(
                          label: filter.value.label,
                          icon: filter.value.icon,
                          selected: _filter == filter.key,
                          onPressed: () => setState(() => _filter = filter.key),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (state.isLoading && state.auctions.isEmpty)
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverList.list(
                  children: const [
                    BrowseCardSkeleton(),
                    SizedBox(height: 20),
                    BrowseCardSkeleton(),
                  ],
                ),
              ),
            if (state.error != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      const Text(
                        'Could not refresh auctions. Please try again.',
                      ),
                      TextButton.icon(
                        onPressed: state.page > 0 && state.hasMore
                            ? () => ref
                                  .read(auctionFeedProvider(_query).notifier)
                                  .loadAuctions(loadMore: true)
                            : _refresh,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
            if (!state.isLoading &&
                state.error == null &&
                state.auctions.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.gavel_outlined, size: 44),
                      SizedBox(height: 16),
                      Text('No auctions here yet'),
                      SizedBox(height: 8),
                      Text(
                        'Choose another filter or check back for new listings.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              sliver: SliverList.builder(
                itemCount: state.auctions.length,
                itemBuilder: (context, index) {
                  final auction = state.auctions[index];
                  return AuctionCard(
                    key: ValueKey(auction.publicId),
                    auction: auction,
                    onTap: () =>
                        context.push(AppRoutes.auction(auction.publicId)),
                  );
                },
              ),
            ),
            if (state.auctions.isNotEmpty && state.hasMore)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  child: OutlinedButton(
                    onPressed: state.isLoading || state.isRefreshing
                        ? null
                        : () => ref
                              .read(auctionFeedProvider(_query).notifier)
                              .loadAuctions(loadMore: true),
                    child: Text(
                      state.isLoading ? 'Loading…' : 'Load more auctions',
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
