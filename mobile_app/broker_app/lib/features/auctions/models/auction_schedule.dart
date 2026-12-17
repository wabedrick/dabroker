/// An auction an owner is scheduling: amounts as typed and the bidding
/// window. Pure so the rules can be unit tested.
class AuctionSchedule {
  const AuctionSchedule({
    required this.propertyId,
    required this.start,
    required this.end,
    required this.startingPrice,
    this.reservePrice = '',
  });

  final String propertyId;
  final DateTime start, end;

  /// As typed; sent as text so no precision is lost.
  final String startingPrice, reservePrice;

  /// A non-negative amount with at most two decimal places, within what the
  /// server stores.
  static bool isAmount(String text) =>
      RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(text) &&
      double.parse(text) <= 9999999999999.99;

  /// Bidding must open in the future and close after it opens.
  bool timesValid(DateTime now) => start.isAfter(now) && end.isAfter(start);

  /// The reserve is optional but, when given, at least the starting price.
  bool get amountsValid =>
      isAmount(startingPrice) &&
      (reservePrice.isEmpty ||
          isAmount(reservePrice) &&
              double.parse(reservePrice) >= double.parse(startingPrice));

  bool ready(DateTime now) => amountsValid && timesValid(now);

  Map<String, dynamic> toRequest() => {
    'property_id': propertyId,
    'start_time': start.toUtc().toIso8601String(),
    'end_time': end.toUtc().toIso8601String(),
    'starting_price': startingPrice,
    if (reservePrice.isNotEmpty) 'reserve_price': reservePrice,
  };
}
