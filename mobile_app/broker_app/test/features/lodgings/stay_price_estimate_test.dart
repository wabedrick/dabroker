import 'package:broker_app/features/lodgings/models/stay_price_estimate.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'room rates multiply both rooms and nights with exact minor-unit arithmetic',
    () {
      expect(
        StayPriceEstimate(rate: 1234.55, nights: 3, rooms: 2).subtotalMinor,
        BigInt.from(740730),
      );
      expect(
        StayPriceEstimate(rate: .29, nights: 3, rooms: 2).subtotalMinor,
        BigInt.from(174),
      );
      expect(
        StayPriceEstimate(rate: 125000.50, nights: 3, rooms: 2).subtotal,
        750003,
      );
      expect(StayPriceEstimate(rate: 0, nights: 1, rooms: 1).subtotal, 0);
    },
  );
  test('calendar nights exclude checkout and ignore elapsed clock hours', () {
    expect(
      StayPriceEstimate.nightsBetween(
        DateTime(2028, 2, 28),
        DateTime(2028, 3, 1),
      ),
      2,
    );
    expect(
      StayPriceEstimate.nightsBetween(
        DateTime(2026, 3, 29, 1),
        DateTime(2026, 3, 30),
      ),
      1,
    );
    expect(
      StayPriceEstimate.nightsBetween(
        DateTime(2026, 1, 1),
        DateTime(2026, 1, 1),
      ),
      0,
    );
  });
  test(
    'large supported stays remain valid and overflow never wraps the total',
    () {
      expect(
        StayPriceEstimate(rate: 900000, nights: 200, rooms: 2).subtotal,
        360000000,
      );
      expect(
        StayPriceEstimate(
          rate: 9999999999.99,
          nights: 365,
          rooms: 5,
        ).fitsBookingLimit,
        isFalse,
      );
      expect(
        StayPriceEstimate(
          rate: 9999999999.99,
          nights: 365,
          rooms: 4000000000,
        ).subtotalMinor,
        greaterThan(BigInt.zero),
      );
      expect(
        () => StayPriceEstimate(rate: 20, nights: 0, rooms: 1),
        throwsArgumentError,
      );
    },
  );
}
