import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/theme/app_theme.dart';
import 'package:broker_app/core/utils/device_time.dart';
import 'package:broker_app/features/home/models/next_step.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// What a guest should do or know next, such as paying before a deadline.
class NextStepCard extends StatelessWidget {
  const NextStepCard({super.key, required this.step});
  final NextStep step;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final booking = step.booking;
    final pay = step.kind == NextStepKind.pay;
    final dueAt = booking.payment?.dueAt;
    final place = booking.lodging?.title ?? 'your stay';
    final title = pay
        ? 'Pay to keep your booking'
        : switch (step.daysToCheckIn) {
            0 => 'You check in today',
            1 => 'You check in tomorrow',
            final days => 'You check in in $days days',
          };
    final detail = pay
        ? [
            place,
            if (dueAt != null) 'pay by ${formatDeviceTime(dueAt)}',
          ].join(' · ')
        : [
            place,
            if (booking.checkInTime != null) 'from ${booking.checkInTime}',
          ].join(' · ');
    return Material(
      color: colors.primaryContainer,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () =>
            context.push(AppRoutes.booking(booking.publicId), extra: booking),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: pay
                    ? AppColors.brandSecondary
                    : colors.primary,
                foregroundColor: pay ? AppColors.textPrimary : colors.onPrimary,
                child: Icon(
                  pay ? Icons.schedule_rounded : Icons.luggage_outlined,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                    Text(
                      detail,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: colors.onPrimaryContainer),
            ],
          ),
        ),
      ),
    );
  }
}
