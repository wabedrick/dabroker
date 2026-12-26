import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/auction.dart';
import '../models/auction_display.dart';
import '../models/auction_schedule.dart';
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
    if (!mounted ||
        (loadMore &&
            (state.isLoading || state.isRefreshing || !state.hasMore))) {
      return;
    }
    final generation = loadMore ? _generation : ++_generation;
    final previous = state;
    final page = loadMore ? state.page + 1 : 1;
    state = AuctionListState(
      auctions: previous.auctions,
      isLoading: !isRefresh,
      isRefreshing: isRefresh,
      page: loadMore ? previous.page : 0,
      hasMore: loadMore && previous.hasMore,
    );
    try {
      final result = await _repository.getAuctionPage(
        page: page,
        status: query.status,
        propertyId: query.propertyId,
      );
      if (!mounted || generation != _generation) return;
      if (result.page != page) {
        throw const FormatException('Unexpected auction page');
      }
      final items = {
        if (loadMore)
          for (final item in previous.auctions) item.publicId: item,
        for (final item in result.items) item.publicId: item,
      };
      state = AuctionListState(
        auctions: List.unmodifiable(items.values),
        page: result.page,
        hasMore: result.page < result.lastPage,
      );
    } catch (error) {
      if (!mounted || generation != _generation) return;
      state = AuctionListState(
        auctions: previous.auctions,
        page: loadMore ? previous.page : 0,
        hasMore: loadMore && previous.hasMore,
        error: error.toString(),
      );
    }
  }
}

final auctionFeedProvider = StateNotifierProvider.autoDispose
    .family<AuctionListNotifier, AuctionListState, AuctionQuery>((ref, query) {
      ref.watch(authStateProvider.select((s) => s.user?.id));
      return AuctionListNotifier(ref.watch(auctionRepositoryProvider), query);
    });
final auctionListProvider =
    StateNotifierProvider.autoDispose<AuctionListNotifier, AuctionListState>((
      ref,
    ) {
      ref.watch(authStateProvider.select((s) => s.user?.id));
      return AuctionListNotifier(ref.watch(auctionRepositoryProvider), (
        status: 'all',
        propertyId: null,
      ));
    });

class AuctionDetailState {
  const AuctionDetailState({
    this.auction,
    this.loading = true,
    this.refreshing = false,
    this.error,
  });
  final Auction? auction;
  final bool loading, refreshing;
  final String? error;
}

class AuctionDetailNotifier extends StateNotifier<AuctionDetailState> {
  AuctionDetailNotifier(this.repository, this.id)
    : super(const AuctionDetailState()) {
    refresh();
  }
  final AuctionRepository repository;
  final String id;
  bool _fetching = false;
  Future<void> refresh() async {
    if (!mounted || _fetching) return;
    _fetching = true;
    state = AuctionDetailState(
      auction: state.auction,
      loading: state.auction == null,
      refreshing: state.auction != null,
    );
    try {
      final auction = await repository.getAuctionDetail(id);
      if (!mounted) return;
      if (auction.publicId != id) {
        throw const FormatException('Unexpected auction response');
      }
      state = AuctionDetailState(auction: auction, loading: false);
    } catch (error) {
      if (mounted) {
        state = AuctionDetailState(
          auction: state.auction,
          loading: false,
          error: error.toString(),
        );
      }
    } finally {
      _fetching = false;
    }
  }
}

final auctionDetailProvider = StateNotifierProvider.autoDispose
    .family<AuctionDetailNotifier, AuctionDetailState, String>((ref, id) {
      ref.watch(authStateProvider.select((s) => s.user?.id));
      return AuctionDetailNotifier(ref.watch(auctionRepositoryProvider), id);
    });

class BidSubmissionState {
  const BidSubmissionState({
    this.isSubmitting = false,
    this.error,
    this.lastBid,
    this.minimumNextBid,
    this.deliveryUnconfirmed = false,
  });
  final bool isSubmitting, deliveryUnconfirmed;
  final String? error;
  final Bid? lastBid;
  final double? minimumNextBid;
}

class BidSubmissionNotifier extends StateNotifier<BidSubmissionState> {
  BidSubmissionNotifier(this.repository, this.actorId, {this.onChanged})
    : super(const BidSubmissionState());
  final AuctionRepository repository;
  final int? actorId;
  final void Function(String id, bool accepted)? onChanged;
  Future<bool> submitBid(
    String id,
    double amount, {
    String? expectedCurrency,
  }) async {
    if (!mounted || state.isSubmitting) return false;
    if (actorId == null ||
        !amount.isFinite ||
        amount < 0 ||
        amount > 9999999999999.99 ||
        double.parse(amount.toStringAsFixed(2)) != amount) {
      state = const BidSubmissionState(
        error: 'Sign in and enter a valid bid amount.',
      );
      return false;
    }
    state = const BidSubmissionState(isSubmitting: true);
    var posting = false;
    try {
      final fresh = await repository.getAuctionDetail(id);
      if (!mounted) return false;
      if (fresh.publicId != id) {
        throw const FormatException('Unexpected auction response');
      }
      if (expectedCurrency != null &&
          fresh.currency.toUpperCase() != expectedCurrency.toUpperCase()) {
        throw const AuctionBidRejected(
          'The currency changed. Close this form and review the auction again.',
          null,
        );
      }
      if (fresh.sellerId == actorId) {
        throw const AuctionBidRejected(
          'Owners cannot bid on their own auctions.',
          null,
        );
      }
      if (!fresh.isLive) {
        throw const AuctionBidRejected(
          'Bidding is not open for this auction. Refresh for its latest status.',
          null,
        );
      }
      if (fresh.needsIdentityToBid) {
        throw const AuctionBidRejected(
          'Verify your identity before bidding.',
          null,
        );
      }
      if (amount < fresh.minimumNextBid) {
        throw AuctionBidRejected(
          'The minimum bid has changed. Review the current amount.',
          fresh.minimumNextBid,
        );
      }
      posting = true;
      final bid = await repository.placeBid(id, amount);
      if (!mounted) return false;
      if (bid.publicId.isEmpty) {
        throw const FormatException('Missing bid receipt');
      }
      state = BidSubmissionState(lastBid: bid);
      onChanged?.call(id, true);
      return true;
    } catch (error) {
      if (!mounted) return false;
      final uncertain =
          posting && (error is! AuctionBidRejected || error.uncertain);
      state = BidSubmissionState(
        error: uncertain
            ? 'Delivery not confirmed. Refresh the auction and check your bid status before retrying.'
            : error.toString(),
        deliveryUnconfirmed: uncertain,
        minimumNextBid: error is AuctionBidRejected ? error.minimum : null,
      );
      onChanged?.call(id, false);
      return false;
    }
  }
}

final bidSubmissionProvider =
    StateNotifierProvider.autoDispose<
      BidSubmissionNotifier,
      BidSubmissionState
    >((ref) {
      final actorId = ref.watch(authStateProvider.select((s) => s.user?.id));
      return BidSubmissionNotifier(
        ref.watch(auctionRepositoryProvider),
        actorId,
        onChanged: (id, accepted) {
          final detail = auctionDetailProvider(id);
          if (ref.exists(detail)) ref.read(detail.notifier).refresh();
          if (accepted) {
            ref.invalidate(auctionFeedProvider);
            ref.invalidate(auctionListProvider);
          }
        },
      );
    });

/// Scheduling an auction: busy while the request runs, with the failure
/// message to show. One request at a time.
class AuctionSchedulingNotifier
    extends StateNotifier<({bool busy, String? error})> {
  AuctionSchedulingNotifier(this._repository, {this.onScheduled})
    : super((busy: false, error: null));

  final AuctionRepository _repository;
  final void Function()? onScheduled;

  /// The new auction, or null when it was not created (see `state.error`).
  Future<Auction?> schedule(AuctionSchedule schedule) async {
    if (state.busy) return null;
    state = (busy: true, error: null);
    try {
      final auction = await _repository.createAuction(schedule.toRequest());
      // Stays busy: the page is replaced by the new auction.
      onScheduled?.call();
      return auction;
    } catch (error) {
      if (mounted) state = (busy: false, error: error.toString());
      return null;
    }
  }

  void clearError() {
    if (state.error != null) state = (busy: state.busy, error: null);
  }
}

final auctionSchedulingProvider =
    StateNotifierProvider.autoDispose<
      AuctionSchedulingNotifier,
      ({bool busy, String? error})
    >(
      (ref) => AuctionSchedulingNotifier(
        ref.watch(auctionRepositoryProvider),
        onScheduled: () => ref.invalidate(auctionFeedProvider),
      ),
    );

/// Formatted start and end times, cached per auction value.
final auctionTimesProvider = Provider.autoDispose.family<AuctionTimes, Auction>(
  (ref, auction) => AuctionTimes(auction),
);

/// Formatted bid history, cached per auction value.
final auctionBidRowsProvider = Provider.autoDispose
    .family<List<AuctionBidRow>, Auction>(
      (ref, auction) => auctionBidRows(auction),
    );
