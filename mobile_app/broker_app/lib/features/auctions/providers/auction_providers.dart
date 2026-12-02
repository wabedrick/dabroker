import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/auction.dart';
import '../repositories/auction_repository.dart';

class AuctionListState {
  final List<Auction> auctions;
  final bool isLoading;
  final bool isRefreshing;
  final String? error;

  const AuctionListState({
    this.auctions = const [],
    this.isLoading = false,
    this.isRefreshing = false,
    this.error,
  });

  AuctionListState copyWith({
    List<Auction>? auctions,
    bool? isLoading,
    bool? isRefreshing,
    String? error,
  }) {
    return AuctionListState(
      auctions: auctions ?? this.auctions,
      isLoading: isLoading ?? this.isLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      error: error,
    );
  }
}

class AuctionListNotifier extends StateNotifier<AuctionListState> {
  final AuctionRepository _repository;

  AuctionListNotifier(this._repository) : super(const AuctionListState()) {
    loadAuctions();
  }

  Future<void> loadAuctions({bool isRefresh = false}) async {
    if (isRefresh) {
      state = state.copyWith(isRefreshing: true, error: null);
    } else {
      state = state.copyWith(isLoading: true, error: null);
    }

    try {
      final items = await _repository.getAuctions();
      state = state.copyWith(
        auctions: items,
        isLoading: false,
        isRefreshing: false,
        error: null,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        isRefreshing: false,
        error: e.toString(),
      );
    }
  }
}

final auctionListProvider =
    StateNotifierProvider.autoDispose<AuctionListNotifier, AuctionListState>((ref) {
  final repo = ref.watch(auctionRepositoryProvider);
  return AuctionListNotifier(repo);
});

final auctionDetailProvider =
    FutureProvider.autoDispose.family<Auction, String>((ref, publicId) async {
  final repo = ref.watch(auctionRepositoryProvider);
  return repo.getAuctionDetail(publicId);
});

class BidSubmissionState {
  final bool isSubmitting;
  final String? error;
  final Bid? lastBid;

  const BidSubmissionState({
    this.isSubmitting = false,
    this.error,
    this.lastBid,
  });
}

class BidSubmissionNotifier extends StateNotifier<BidSubmissionState> {
  final AuctionRepository _repository;
  final Ref _ref;

  BidSubmissionNotifier(this._repository, this._ref)
      : super(const BidSubmissionState());

  Future<bool> submitBid(String auctionPublicId, double amount) async {
    state = const BidSubmissionState(isSubmitting: true);
    try {
      final bid = await _repository.placeBid(auctionPublicId, amount);
      state = BidSubmissionState(isSubmitting: false, lastBid: bid);
      // Invalidate the detail provider and list provider so UI immediately updates
      _ref.invalidate(auctionDetailProvider(auctionPublicId));
      _ref.read(auctionListProvider.notifier).loadAuctions(isRefresh: true);
      return true;
    } catch (e) {
      state = BidSubmissionState(isSubmitting: false, error: e.toString());
      return false;
    }
  }
}

final bidSubmissionProvider =
    StateNotifierProvider.autoDispose<BidSubmissionNotifier, BidSubmissionState>((ref) {
  final repo = ref.watch(auctionRepositoryProvider);
  return BidSubmissionNotifier(repo, ref);
});
