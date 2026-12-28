import 'package:broker_app/data/models/booking.dart';

enum NextStepKind { pay, checkIn }

/// The one thing a guest should do or know next about their trips.
class NextStep {
  const NextStep._(this.kind, this.booking, this.daysToCheckIn);
  final NextStepKind kind;
  final Booking booking;

  /// Whole days until check-in; 0 is today.
  final int daysToCheckIn;

  /// Paying before a deadline comes first, soonest deadline first, then the
  /// nearest confirmed check-in within [horizonDays]. Null when neither.
  static NextStep? of(
    Iterable<Booking> bookings,
    DateTime now, {
    int horizonDays = 3,
  }) {
    int days(Booking booking) => DateTime.utc(
      booking.checkIn.year,
      booking.checkIn.month,
      booking.checkIn.day,
    ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;

    final unpaid =
        bookings.where((booking) {
          final payment = booking.payment;
          return payment != null &&
              payment.canPay &&
              (payment.dueAt == null || payment.dueAt!.isAfter(now));
        }).toList()..sort((a, b) {
          final first = a.payment!.dueAt, second = b.payment!.dueAt;
          if (first == null || second == null) {
            return first == second ? 0 : (first == null ? 1 : -1);
          }
          return first.compareTo(second);
        });
    if (unpaid.isNotEmpty) {
      return NextStep._(NextStepKind.pay, unpaid.first, days(unpaid.first));
    }

    final arriving =
        bookings
            .where(
              (booking) =>
                  booking.status == 'confirmed' &&
                  days(booking) >= 0 &&
                  days(booking) <= horizonDays,
            )
            .toList()
          ..sort((a, b) => a.checkIn.compareTo(b.checkIn));
    return arriving.isEmpty
        ? null
        : NextStep._(
            NextStepKind.checkIn,
            arriving.first,
            days(arriving.first),
          );
  }
}
