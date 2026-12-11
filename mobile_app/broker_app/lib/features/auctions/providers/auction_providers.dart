import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/auction.dart';
import '../repositories/auction_repository.dart';

typedef AuctionQuery = ({String status, String? propertyId});

class AuctionListState {
  const AuctionListState({
    this.auctions = const [],
    this.isLoading = false,
    this.isRefreshing = false,
    this.error,
    this.page = 0,
    this.hasMore = true,
  });
  final List<Auction> auctions;
  final bool isLoading, isRefreshing, hasMore;
  final String? error;
  final int page;
}

class AuctionListNotifier extends StateNotifier<AuctionListState> {
  AuctionListNotifier(this._repository, this.query)
    : super(const AuctionListState()) {
    loadAuctions();
  }
  final AuctionRepository _repository;
  final AuctionQuery query;
  int _generation = 0;
  Future<void> loadAuctions({
    bool isRefresh = false,
    bool loadMore = false,
  }) async {
    if (loadMore && (state.isLoading || state.isRefreshing || !state.hasMore))
      return;
    final generation = loadMore ? _generation : ++_generation;
    final previous = state;
    final page = loadMore ? state.page + 1 : 1;
    state = AuctionListState(
      auctions: previous.auctions,
      isLoading: !isRefresh,
      isRefreshing: isRefresh,
      page: previous.page,
      hasMore: previous.hasMore,
    );
    try {
      final result = await _repository.getAuctionPage(
        page: page,
        status: query.status,
        propertyId: query.propertyId,
      );
      if (!mounted || generation != _generation) return;
      final items = loadMore
          ? [...previous.auctions, ...result.items]
          : result.items;
      state = AuctionListState(
        auctions: {
          for (final item in items) item.publicId: item,
        }.values.toList(),
        page: result.page,
        hasMore: result.page < result.lastPage,
      );
    } catch (error) {
      if (!mounted || generation != _generation) return;
      state = AuctionListState(
        auctions: previous.auctions,
        page: previous.page,
        hasMore: previous.hasMore,
        error: error.toString(),
      );
    }
  }
}

final auctionFeedProvider = StateNotifierProvider.autoDispose
    .family<AuctionListNotifier, AuctionListState, AuctionQuery>(
      (ref, query) =>
          AuctionListNotifier(ref.watch(auctionRepositoryProvider), query),
    );
final auctionListProvider =
    StateNotifierProvider.autoDispose<AuctionListNotifier, AuctionListState>(
      (ref) => AuctionListNotifier(ref.watch(auctionRepositoryProvider), (
        status: 'all',
        propertyId: null,
      )),
    );
final auctionDetailProvider = FutureProvider.autoDispose
    .family<Auction, String>(
      (ref, publicId) =>
          ref.watch(auctionRepositoryProvider).getAuctionDetail(publicId),
    );

class BidSubmissionState {
  const BidSubmissionState({
    this.isSubmitting = false,
    this.error,
    this.lastBid,
    this.minimumNextBid,
  });
  final bool isSubmitting;
  final String? error;
  final Bid? lastBid;
  final double? minimumNextBid;
}

class BidSubmissionNotifier extends StateNotifier<BidSubmissionState> {
  BidSubmissionNotifier(this._repository, this._ref)
    : super(const BidSubmissionState());
  final AuctionRepository _repository;
  final Ref _ref;
  Future<bool> submitBid(String publicId, double amount) async {
    if (state.isSubmitting) return false;
    state = const BidSubmissionState(isSubmitting: true);
    try {
      final bid = await _repository.placeBid(publicId, amount);
      if (!mounted) return true;
      state = BidSubmissionState(lastBid: bid);
      _ref.invalidate(auctionDetailProvider(publicId));
      _ref.invalidate(auctionFeedProvider);
      _ref.invalidate(auctionListProvider);
      return true;
    } catch (error) {
      if (mounted) {
        state = BidSubmissionState(
          error: error.toString(),
          minimumNextBid: error is AuctionBidRejected ? error.minimum : null,
        );
        _ref.invalidate(auctionDetailProvider(publicId));
      }
      return false;
    }
  }
}

final bidSubmissionProvider =
    StateNotifierProvider.autoDispose<
      BidSubmissionNotifier,
      BidSubmissionState
    >(
      (ref) => BidSubmissionNotifier(ref.watch(auctionRepositoryProvider), ref),
    );
