import 'package:flutter/material.dart';

class BookingTimeline extends StatelessWidget {
  const BookingTimeline({
    super.key,
    required this.status,
  });

  final String status;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    // Ordered steps for a typical booking
    final steps = [
      (key: 'requested', label: 'Requested'),
      (key: 'confirmed', label: 'Confirmed'),
      (key: 'check_in', label: 'Check-in'),
      (key: 'completed', label: 'Completed'),
    ];

    int currentIndex = -1;
    bool isCancelled = status == 'cancelled';
    bool isRejected = status == 'rejected';

    if (isCancelled || isRejected) {
      currentIndex = 0; // Failed early
    } else {
      switch (status) {
        case 'pending':
          currentIndex = 0;
          break;
        case 'confirmed':
        case 'approved':
          currentIndex = 1;
          break;
        case 'checked_in':
          currentIndex = 2;
          break;
        case 'completed':
          currentIndex = 3;
          break;
        default:
          currentIndex = 0;
      }
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final stepWidth = constraints.maxWidth / steps.length;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Stack(
            children: [
              // Background line
              Positioned(
                top: 14,
                left: stepWidth / 2,
                right: stepWidth / 2,
                child: Container(
                  height: 2,
                  color: colorScheme.outlineVariant.withAlpha(50),
                ),
              ),
              // Active line
              if (currentIndex > 0 && !isCancelled && !isRejected)
                Positioned(
                  top: 14,
                  left: stepWidth / 2,
                  width: stepWidth * currentIndex,
                  child: Container(
                    height: 2,
                    color: colorScheme.primary,
                  ),
                ),
              // Steps
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: steps.asMap().entries.map((entry) {
                  final index = entry.key;
                  final step = entry.value;

                  final isCompleted = index < currentIndex;
                  final isCurrent = index == currentIndex;

                  Color dotColor;
                  IconData? icon;

                  if (isCancelled || isRejected) {
                    if (isCurrent) {
                      dotColor = colorScheme.error;
                      icon = Icons.close;
                    } else {
                      dotColor = colorScheme.outlineVariant.withAlpha(50);
                    }
                  } else {
                    if (isCompleted) {
                      dotColor = colorScheme.primary;
                      icon = Icons.check;
                    } else if (isCurrent) {
                      dotColor = colorScheme.primary;
                    } else {
                      dotColor = colorScheme.outlineVariant.withAlpha(50);
                    }
                  }

                  return SizedBox(
                    width: stepWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isCurrent && !isCancelled && !isRejected ? colorScheme.surface : dotColor,
                            border: isCurrent && !isCancelled && !isRejected
                                ? Border.all(color: colorScheme.primary, width: 2)
                                : null,
                          ),
                          child: icon != null
                              ? Icon(icon, size: 16, color: colorScheme.onPrimary)
                              : (isCurrent && !isCancelled && !isRejected
                                  ? Center(
                                      child: Container(
                                        width: 12,
                                        height: 12,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: colorScheme.primary,
                                        ),
                                      ),
                                    )
                                  : null),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          isCurrent && (isCancelled || isRejected)
                              ? (isCancelled ? 'Cancelled' : 'Rejected')
                              : step.label,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: (isCompleted || isCurrent)
                                    ? colorScheme.onSurface
                                    : colorScheme.onSurfaceVariant,
                                fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                              ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        );
      },
    );
  }
}
