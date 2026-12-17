import 'package:broker_app/core/utils/device_time.dart';
import 'package:broker_app/core/utils/money_format.dart';
import 'auction.dart';

/// Auction amount as shown to people: whole numbers without decimals.
String auctionMoney(num amount, String currency) => formatMoney(
  amount,
  currency,
  compact: false,
  fractionDigits: amount.remainder(1) == 0 ? 0 : 2,
);

/// Start and end times in the device's time zone.
class AuctionTimes {
  AuctionTimes(Auction auction)
    : start = formatDeviceTime(auction.startTime),
      end = formatDeviceTime(auction.endTime);
  final String start, end;
}

typedef AuctionBidRow = ({String amount, String time});

/// Bid history rows, formatted once per auction value.
List<AuctionBidRow> auctionBidRows(Auction auction) => List.unmodifiable([
  for (final bid in auction.bids)
    (
      amount: auctionMoney(bid.amount, auction.currency),
      time: formatDeviceTime(bid.createdAt),
    ),
]);
