import 'package:broker_app/features/marketplace/models/promotion.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'included schedule is capped by the plan end minus its full duration',
    () {
      final now = DateTime(2026, 12, 15, 12);
      final boost = IncludedBoost(
        canReserve: true,
        durationDays: 2,
        resetsAt: DateTime(2027, 1, 1),
        subscriptionEndsAt: DateTime(2026, 12, 20, 12),
      );
      expect(boost.scheduleEnd(now), DateTime(2026, 12, 18, 12));
      expect(boost.allowsStart(DateTime(2026, 12, 18, 12), now), isTrue);
      expect(boost.allowsStart(DateTime(2026, 12, 18, 12, 1), now), isFalse);
      expect(
        boost.allowsStart(now.subtract(const Duration(seconds: 1)), now),
        isFalse,
      );
    },
  );
  test('reset timestamps keep their instant while dates are device-local', () {
    final reset = DateTime.parse('2027-01-01T00:00:00+03:00');
    final boost = IncludedBoost(canReserve: true, resetsAt: reset);
    final end = boost.scheduleEnd(DateTime(2026, 12, 15));
    expect(end, DateTime.utc(2026, 12, 31, 20, 59).toLocal());
    expect(end.isUtc, isFalse);
  });
  test(
    'legacy fallback handles leap-year month ends without extending the allowance',
    () {
      const boost = IncludedBoost(canReserve: true);
      expect(
        boost.scheduleEnd(DateTime(2028, 2, 10)),
        DateTime(2028, 2, 29, 23, 59),
      );
      expect(
        boost.allowsStart(DateTime(2028, 3, 1), DateTime(2028, 2, 10)),
        isFalse,
      );
      expect(
        const IncludedBoost().allowsStart(
          DateTime(2028, 2, 11),
          DateTime(2028, 2, 10),
        ),
        isFalse,
      );
    },
  );
  test(
    'package picker covers its final calendar day across year boundaries',
    () {
      final end = packageScheduleEnd(DateTime(2026, 12, 15, 12));
      expect(end, DateTime(2027, 3, 14, 23, 59, 59, 999, 999));
    },
  );
}
