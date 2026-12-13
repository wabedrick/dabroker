import 'dart:async';
import 'package:broker_app/features/auctions/models/auction.dart';
import 'package:broker_app/features/auctions/models/auction_moment.dart';
import 'package:broker_app/features/auctions/providers/auction_providers.dart';
import 'package:broker_app/features/auctions/repositories/auction_repository.dart';
import 'package:flutter_test/flutter_test.dart';

Auction snapshot({
  String id = 'auction',
  String status = 'active',
  int seller = 99,
  String currency = 'UGX',
  DateTime? end,
  String? viewer,
}) => Auction(
  id: 1,
  publicId: id,
  propertyId: 1,
  sellerId: seller,
  startTime: DateTime.now().subtract(const Duration(hours: 1)),
  endTime: end ?? DateTime.now().add(const Duration(hours: 1)),
  startingPrice: 100000,
  status: status,
  createdAt: DateTime(2026),
  serverMinimumNextBid: 101000,
  auctionCurrency: currency,
  viewerBidStatus: viewer,
);
Bid receipt() => Bid(
  id: 1,
  publicId: 'receipt',
  auctionId: 1,
  userId: 0,
  amount: 101000,
  createdAt: DateTime(2026),
);

class Repository extends Fake implements AuctionRepository {
  final reads = <Completer<Auction>>[];
  final writes = <Completer<Bid>>[];
  final pages = <({int page, Completer<AuctionPage> result})>[];
  @override
  Future<Auction> getAuctionDetail(String id) {
    final c = Completer<Auction>();
    reads.add(c);
    return c.future;
  }

  @override
  Future<Bid> placeBid(String id, double amount) {
    final c = Completer<Bid>();
    writes.add(c);
    return c.future;
  }

  @override
  Future<AuctionPage> getAuctionPage({
    int page = 1,
    String status = 'all',
    String? propertyId,
  }) {
    final c = Completer<AuctionPage>();
    pages.add((page: page, result: c));
    return c.future;
  }
}

Future<void> drain() => Future<void>.delayed(Duration.zero);
void main() {
  late Repository repository;
  setUp(() => repository = Repository());
  test(
    'bid parsing accepts explicit thousands and rejects ambiguous or invalid amounts',
    () {
      expect(parseAuctionBid('1,234.50'), 1234.5);
      expect(parseAuctionBid(' 1234 '), 1234);
      for (final input in [
        '1,23',
        '1e6',
        '10K',
        '-1',
        'NaN',
        'Infinity',
        '1.001',
        '10000000000000',
      ]) {
        expect(parseAuctionBid(input), null, reason: input);
      }
    },
  );
  test('fallback increments use cents rather than floating point addition', () {
    final auction = Auction(
      id: 1,
      publicId: 'a',
      propertyId: 1,
      sellerId: 2,
      startTime: DateTime(2026),
      endTime: DateTime(2030),
      startingPrice: .1,
      status: 'active',
      createdAt: DateTime(2026),
      serverBidIncrement: .2,
    );
    expect(auction.minimumNextBid, .3);
  });
  test('countdown closes exactly at the server-adjusted deadline', () {
    final now = DateTime.now();
    final auction = snapshot(end: now.add(const Duration(seconds: 1)));
    expect(AuctionMoment(auction, now).live, true);
    expect(AuctionMoment(auction, auction.endTime).live, false);
    expect(AuctionMoment(auction, auction.endTime).ended, true);
  });
  test(
    'detail refresh is single flight and failure retains the last snapshot',
    () async {
      final feed = AuctionDetailNotifier(repository, 'auction');
      addTearDown(feed.dispose);
      final initial = snapshot(viewer: 'leading');
      repository.reads.single.complete(initial);
      await drain();
      final read = feed.refresh();
      await feed.refresh();
      expect(repository.reads.length, 2);
      repository.reads.last.completeError(Exception('offline'));
      await read;
      expect(identical(feed.state.auction, initial), true);
      expect(feed.state.error, isNotNull);
      final retry = feed.refresh();
      repository.reads.last.complete(snapshot(viewer: 'outbid'));
      await retry;
      expect(feed.state.error, null);
      expect(feed.state.auction!.viewerBidStatus, 'outbid');
    },
  );
  test(
    'failed feed refresh retires page offsets while preserving visible auctions',
    () async {
      final feed = AuctionListNotifier(repository, (
        status: 'live',
        propertyId: null,
      ));
      addTearDown(feed.dispose);
      repository.pages.single.result.complete(
        AuctionPage(items: [snapshot()], page: 1, lastPage: 2),
      );
      await drain();
      final more = feed.loadAuctions(loadMore: true);
      final refresh = feed.loadAuctions(isRefresh: true);
      repository.pages[1].result.complete(
        AuctionPage(items: [snapshot(id: 'stale')], page: 2, lastPage: 2),
      );
      await more;
      repository.pages[2].result.completeError(Exception('offline'));
      await refresh;
      expect(feed.state.auctions.single.publicId, 'auction');
      expect(feed.state.hasMore, false);
      expect(feed.state.page, 0);
    },
  );
  test(
    'guest, seller, closed auctions and changed currencies never reach the bid endpoint',
    () async {
      final guest = BidSubmissionNotifier(repository, null);
      addTearDown(guest.dispose);
      expect(await guest.submitBid('auction', 101000), false);
      expect(repository.reads, isEmpty);
      for (final current in [
        snapshot(seller: 1),
        snapshot(status: 'cancelled'),
        snapshot(currency: 'USD'),
      ]) {
        final feed = BidSubmissionNotifier(repository, 1);
        final result = feed.submitBid(
          'auction',
          101000,
          expectedCurrency: 'UGX',
        );
        repository.reads.last.complete(current);
        expect(await result, false);
        feed.dispose();
      }
      expect(repository.writes, isEmpty);
    },
  );
  test('preflight updates a stale minimum without posting', () async {
    final feed = BidSubmissionNotifier(repository, 1);
    addTearDown(feed.dispose);
    final result = feed.submitBid('auction', 100000);
    repository.reads.single.complete(snapshot());
    expect(await result, false);
    expect(feed.state.minimumNextBid, 101000);
    expect(repository.writes, isEmpty);
  });
  test(
    'bid preflight and submission are single flight and require a receipt',
    () async {
      final feed = BidSubmissionNotifier(repository, 1);
      addTearDown(feed.dispose);
      final result = feed.submitBid('auction', 101000);
      expect(await feed.submitBid('auction', 101000), false);
      repository.reads.single.complete(snapshot());
      await drain();
      expect(repository.writes.length, 1);
      repository.writes.single.complete(receipt());
      expect(await result, true);
      expect(feed.state.lastBid!.publicId, 'receipt');
    },
  );
  test(
    'session disposal during preflight prevents a post and late receipts cannot report success',
    () async {
      final first = BidSubmissionNotifier(repository, 1);
      final reading = first.submitBid('auction', 101000);
      first.dispose();
      repository.reads.last.complete(snapshot());
      expect(await reading, false);
      expect(repository.writes, isEmpty);
      final second = BidSubmissionNotifier(repository, 2);
      final posting = second.submitBid('auction', 101000);
      repository.reads.last.complete(snapshot());
      await drain();
      second.dispose();
      repository.writes.last.complete(receipt());
      expect(await posting, false);
    },
  );
  test('uncertain delivery is retained without an automatic retry', () async {
    final feed = BidSubmissionNotifier(repository, 1);
    addTearDown(feed.dispose);
    final result = feed.submitBid('auction', 101000);
    repository.reads.single.complete(snapshot());
    await drain();
    repository.writes.single.completeError(
      const AuctionBidRejected('Timeout', null, uncertain: true),
    );
    expect(await result, false);
    expect(feed.state.deliveryUnconfirmed, true);
    expect(repository.writes.length, 1);
  });
}
