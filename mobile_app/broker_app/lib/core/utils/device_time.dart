import 'package:intl/intl.dart';

/// Recreate local time from the instant so a changed device zone is respected.
DateTime deviceLocalTime(DateTime instant) =>
    DateTime.fromMicrosecondsSinceEpoch(
      instant.microsecondsSinceEpoch,
      isUtc: true,
    ).toLocal();

String deviceZoneLabel(DateTime instant) {
  final offset = deviceLocalTime(instant).timeZoneOffset;
  final minutes = offset.inMinutes.abs();
  return 'UTC${offset.isNegative ? '-' : '+'}${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';
}

String formatDeviceTime(DateTime instant) =>
    '${DateFormat('MMM d, y · HH:mm').format(deviceLocalTime(instant))} (${deviceZoneLabel(instant)})';
