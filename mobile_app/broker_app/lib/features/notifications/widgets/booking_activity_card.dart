import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/account_activity.dart';

String shortBookingReference(String id) =>
    id.substring(0, id.length > 8 ? 8 : id.length).toUpperCase();

class BookingActivityCard extends StatelessWidget {
  const BookingActivityCard({
    super.key,
    required this.activity,
    required this.unread,
    required this.onTap,
  });

  final AccountActivity activity;
  final bool unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final text = theme.textTheme;
    final cancelled = activity.isCancellation;
    final accent = cancelled ? colors.error : colors.primary;
    final icon = switch (activity.type) {
      'booking.confirmed' => Icons.event_available_rounded,
      'booking.completed' => Icons.task_alt_rounded,
      _ => cancelled ? Icons.event_busy_rounded : Icons.calendar_month_rounded,
    };
    final body = switch (activity.type) {
      'booking.requested' => activity.body.replaceFirst(
        RegExp(r'^New booking request for '),
        '',
      ),
      'booking.status' => activity.body.replaceFirstMapped(
        RegExp(r'^Your booking for (.+) has been cancelled\.$'),
        (match) => match[1]!,
      ),
      'booking.cancelled_by_host' => activity.body.replaceFirst(
        RegExp(r'^The host cancelled your booking at '),
        'By host · ',
      ),
      'booking.cancelled_by_guest' => activity.body.replaceFirstMapped(
        RegExp(r'^(.+?) cancelled their booking at '),
        (match) => 'By ${match[1]} · ',
      ),
      _ => activity.body,
    };
    final title = activity.type == 'booking.status' && cancelled
        ? 'Booking cancelled'
        : activity.title;
    final reference = shortBookingReference(activity.bookingId!);
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: unread
              ? colors.primary.withValues(alpha: .55)
              : colors.outlineVariant,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: .10),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Icon(icon, color: accent, size: 22),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      style: text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                  ),
                  if (unread)
                    Semantics(
                      label: 'Unread',
                      child: CircleAvatar(
                        radius: 4,
                        backgroundColor: colors.primary,
                      ),
                    ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
              if (body.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(body, style: text.bodyMedium?.copyWith(height: 1.45)),
              ],
              Divider(
                height: 26,
                color: colors.outlineVariant.withValues(alpha: .65),
              ),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    Text(
                      'Ref #$reference',
                      style: text.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: .5,
                      ),
                    ),
                    Text(
                      DateFormat(
                        'MMM d, h:mm a',
                      ).format(activity.createdAt.toLocal()),
                      style: text.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
