import 'package:broker_app/core/utils/device_time.dart';
import 'package:intl/intl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'the same auction instant has the same device-local display for different API offsets',
    () {
      final values = [
        '2026-12-20T09:30:00Z',
        '2026-12-20T12:30:00+03:00',
        '2026-12-20T15:15:00+05:45',
        '2026-12-20T04:30:00-05:00',
      ];
      final displays = values
          .map((value) => formatDeviceTime(DateTime.parse(value)))
          .toSet();
      expect(displays, hasLength(1));
      final instant = DateTime.parse(values.first);
      expect(
        displays.single,
        startsWith(DateFormat('MMM d, y · HH:mm').format(instant.toLocal())),
      );
      expect(deviceLocalTime(instant).isUtc, isFalse);
      expect(
        deviceLocalTime(instant).microsecondsSinceEpoch,
        instant.microsecondsSinceEpoch,
      );
    },
  );
  test(
    'device display handles date rollover and includes the applicable UTC offset',
    () {
      for (final text in [
        '2027-01-01T00:30:00+14:00',
        '2026-12-31T23:45:00-12:00',
      ]) {
        final instant = DateTime.parse(text);
        expect(
          formatDeviceTime(instant),
          contains(DateFormat('MMM d, y · HH:mm').format(instant.toLocal())),
        );
        expect(
          deviceZoneLabel(instant),
          matches(RegExp(r'^UTC[+-]\d{2}:\d{2}$')),
        );
      }
    },
  );
}
