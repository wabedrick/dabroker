import 'package:broker_app/features/auctions/models/auction_schedule.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 18, 12);
  AuctionSchedule schedule({
    String starting = '1000',
    String reserve = '',
    Duration opens = const Duration(hours: 1),
    Duration closes = const Duration(days: 1),
  }) => AuctionSchedule(
    propertyId: 'p1',
    start: now.add(opens),
    end: now.add(closes),
    startingPrice: starting,
    reservePrice: reserve,
  );

  test('amounts', () {
    expect(AuctionSchedule.isAmount('0'), isTrue);
    expect(AuctionSchedule.isAmount('10.50'), isTrue);
    expect(AuctionSchedule.isAmount('10.505'), isFalse);
    expect(AuctionSchedule.isAmount('-1'), isFalse);
    expect(AuctionSchedule.isAmount('1e3'), isFalse);
    expect(AuctionSchedule.isAmount('99999999999999'), isFalse);
    expect(schedule(reserve: '999').amountsValid, isFalse);
    expect(schedule(reserve: '1000').amountsValid, isTrue);
  });

  test('bidding window', () {
    expect(schedule().ready(now), isTrue);
    expect(schedule(opens: -const Duration(minutes: 1)).ready(now), isFalse);
    expect(
      schedule(closes: const Duration(minutes: 30)).timesValid(now),
      isFalse,
    );
  });

  test('request keeps amounts as typed and sends times in UTC', () {
    expect(schedule(starting: '1000.50').toRequest(), {
      'property_id': 'p1',
      'start_time': '2026-12-18T13:00:00.000Z',
      'end_time': '2026-12-19T12:00:00.000Z',
      'starting_price': '1000.50',
    });
    expect(schedule(reserve: '2000').toRequest()['reserve_price'], '2000');
  });
}
