import 'package:broker_app/data/models/booking.dart';
import 'package:broker_app/data/models/booking_payment.dart';
import 'package:broker_app/features/home/models/next_step.dart';
import 'package:flutter_test/flutter_test.dart';

Booking _booking(
  String id,
  DateTime checkIn, {
  String status = 'confirmed',
  BookingPayment? payment,
}) => Booking(
  id: 1,
  publicId: id,
  userId: 1,
  lodgingId: 1,
  checkIn: checkIn,
  checkOut: checkIn.add(const Duration(days: 2)),
  guestsCount: 1,
  totalPrice: 1,
  status: status,
  payment: payment,
);

void main() {
  final now = DateTime(2027, 1, 10, 22);

  test('the soonest open payment deadline comes before a check-in', () {
    final step = NextStep.of([
      _booking('today', DateTime(2027, 1, 10)),
      _booking(
        'later',
        DateTime(2027, 2, 1),
        payment: BookingPayment(
          status: 'unpaid',
          canPay: true,
          dueAt: now.add(const Duration(hours: 20)),
        ),
      ),
      _booking(
        'sooner',
        DateTime(2027, 3, 1),
        payment: BookingPayment(
          status: 'unpaid',
          canPay: true,
          dueAt: now.add(const Duration(hours: 5)),
        ),
      ),
    ], now)!;
    expect(step.kind, NextStepKind.pay);
    expect(step.booking.publicId, 'sooner');
  });

  test('passed deadlines and closed payments are not offered', () {
    expect(
      NextStep.of([
        _booking(
          'late',
          DateTime(2027, 2, 1),
          payment: BookingPayment(
            status: 'unpaid',
            canPay: true,
            dueAt: now.subtract(const Duration(minutes: 1)),
          ),
        ),
        _booking(
          'paid',
          DateTime(2027, 2, 1),
          payment: const BookingPayment(status: 'paid'),
        ),
      ], now),
      isNull,
    );
  });

  test('check-ins count calendar days and only confirmed, close ones', () {
    final step = NextStep.of([
      _booking('pending', DateTime(2027, 1, 10), status: 'pending'),
      _booking('started', DateTime(2027, 1, 9)),
      _booking('far', DateTime(2027, 1, 14)),
      _booking('tomorrow', DateTime(2027, 1, 11)),
      _booking('third', DateTime(2027, 1, 13)),
    ], now)!;
    expect(step.kind, NextStepKind.checkIn);
    expect(step.booking.publicId, 'tomorrow');
    // Two hours away, but still tomorrow.
    expect(step.daysToCheckIn, 1);
    expect(NextStep.of([_booking('far', DateTime(2027, 1, 14))], now), isNull);
  });
}
