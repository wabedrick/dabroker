import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/skeleton_box.dart';
import '../models/auction.dart';
import '../providers/auction_providers.dart';
import '../widgets/auction_card.dart';
import 'auction_detail_screen.dart';

class AuctionListScreen extends ConsumerStatefulWidget {
  const AuctionListScreen({super.key});

  @override
  ConsumerState<AuctionListScreen> createState() => _AuctionListScreenState();
}

class _AuctionListScreenState extends ConsumerState<AuctionListScreen> {
  String _selectedFilter = 'all'; // 'all', 'live', 'upcoming', 'ended'

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(auctionListProvider);
    final theme = Theme.of(context);

    final filteredAuctions = state.auctions.where((auction) {
      if (_selectedFilter == 'live') return auction.isLive;
      if (_selectedFilter == 'upcoming') return auction.isUpcoming;
      if (_selectedFilter == 'ended') return auction.isEnded;
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text(
          'Property Auctions',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh Auctions',
            onPressed: () {
              ref.read(auctionListProvider.notifier).loadAuctions(isRefresh: true);
            },
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Container(
            height: 48,
            margin: const EdgeInsets.only(bottom: 8),
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _buildFilterChip('all', 'All Auctions', Icons.all_inclusive),
                const SizedBox(width: 8),
                _buildFilterChip('live', 'Live Now 🔴', Icons.local_fire_department),
                const SizedBox(width: 8),
                _buildFilterChip('upcoming', 'Upcoming', Icons.schedule),
                const SizedBox(width: 8),
                _buildFilterChip('ended', 'Ended', Icons.history),
              ],
            ),
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await ref.read(auctionListProvider.notifier).loadAuctions(isRefresh: true);
        },
        child: _buildBody(context, state, filteredAuctions),
      ),
    );
  }

  Widget _buildFilterChip(String value, String label, IconData icon) {
    final isSelected = _selectedFilter == value;
    final colorScheme = Theme.of(context).colorScheme;

    return FilterChip(
      selected: isSelected,
      label: Text(label),
      avatar: Icon(
        icon,
        size: 16,
        color: isSelected ? colorScheme.onPrimary : colorScheme.onSurfaceVariant,
      ),
      selectedColor: colorScheme.primary,
      labelStyle: TextStyle(
        color: isSelected ? colorScheme.onPrimary : colorScheme.onSurface,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
        fontSize: 13,
      ),
      onSelected: (_) {
        setState(() {
          _selectedFilter = value;
        });
      },
    );
  }

  Widget _buildBody(
    BuildContext context,
    AuctionListState state,
    List<Auction> auctions,
  ) {
    if (state.isLoading && state.auctions.isEmpty) {
      return ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: 4,
        itemBuilder: (_, __) => const Padding(
          padding: EdgeInsets.only(bottom: 16),
          child: SkeletonBox(
            width: double.infinity,
            height: 240,
            borderRadius: 16,
          ),
        ),
      );
    }

    if (state.error != null && state.auctions.isEmpty) {
      return Center(
        child: AppErrorView(
          error: state.error!,
          onRetry: () => ref.read(auctionListProvider.notifier).loadAuctions(),
        ),
      );
    }

    if (auctions.isEmpty) {
      return ListView(
        children: [
          SizedBox(height: MediaQuery.of(context).size.height * 0.2),
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Text('🔨', style: TextStyle(fontSize: 38)),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'No auctions found',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _selectedFilter == 'all'
                      ? 'Check back soon for new property bidding listings.'
                      : 'Try selecting a different filter category.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ],
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: auctions.length,
      itemBuilder: (context, index) {
        final auction = auctions[index];
        return AuctionCard(
          auction: auction,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => AuctionDetailScreen(auctionPublicId: auction.publicId),
              ),
            );
          },
        );
      },
    );
  }
}
