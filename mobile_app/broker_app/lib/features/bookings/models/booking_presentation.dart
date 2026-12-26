import 'package:broker_app/core/utils/money_format.dart';
import 'package:broker_app/data/models/booking.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

final bookingPresentationProvider = Provider.autoDispose
    .family<BookingPresentation, Booking>(
      (ref, booking) => BookingPresentation(booking),
    );

class BookingPresentation {
  BookingPresentation(Booking booking)
    : checkIn = [
        DateFormat('EEE, MMM d, y').format(booking.checkIn),
        if (booking.checkInTime != null) 'from ${booking.checkInTime}',
      ].join(' '),
      checkOut = DateFormat('EEE, MMM d, y').format(booking.checkOut),
      dates =
          '${DateFormat.yMMMd().format(booking.checkIn)} – ${DateFormat.yMMMd().format(booking.checkOut)}',
      created = booking.createdAt == null
          ? null
          : DateFormat.yMMMd().format(booking.createdAt!.toLocal()),
      nights =
          DateTime.utc(
                booking.checkOut.year,
                booking.checkOut.month,
                booking.checkOut.day,
              )
              .difference(
                DateTime.utc(
                  booking.checkIn.year,
                  booking.checkIn.month,
                  booking.checkIn.day,
                ),
              )
              .inDays,
      price = formatMoney(
        booking.totalPrice,
        booking.priceCurrency ?? booking.lodging?.currency,
        compact: false,
        fractionDigits: booking.totalPrice.remainder(1) == 0 ? 0 : 2,
      );
  final String checkIn, checkOut, dates, price;
  final String? created;
  final int nights;
}
