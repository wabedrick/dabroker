/// Room prices are stored with two decimal places by the booking API.
class StayPriceEstimate {
  StayPriceEstimate({
    required num rate,
    required this.nights,
    required this.rooms,
  }) {
    if (!rate.isFinite || rate < 0 || nights < 1 || rooms < 1) {
      throw ArgumentError(
        'A stay needs a valid rate, positive nights and rooms.',
      );
    }
    nightlyMinor = (rate * 100).round();
  }
  final int nights, rooms;
  late final int nightlyMinor;
  BigInt get subtotalMinor =>
      BigInt.from(nightlyMinor) * BigInt.from(nights) * BigInt.from(rooms);
  bool get fitsBookingLimit => subtotalMinor <= BigInt.from(999999999999999);
  double get subtotal => subtotalMinor.toDouble() / 100;

  /// Calendar nights, independent of 23/25-hour daylight-saving days.
  static int nightsBetween(DateTime start, DateTime end) => DateTime.utc(
    end.year,
    end.month,
    end.day,
  ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
}
