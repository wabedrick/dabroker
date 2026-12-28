import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';

class LodgingInventoryPanel extends StatelessWidget {
  const LodgingInventoryPanel({
    super.key,
    required this.dates,
    required this.loading,
    required this.onChooseDates,
    required this.onRefresh,
    this.availableRooms,
    this.error,
  });
  final DateTimeRange dates;
  final bool loading;
  final int? availableRooms;
  final String? error;
  final VoidCallback onChooseDates, onRefresh;
  @override
  Widget build(BuildContext context) => Card(
    elevation: 0,
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Room availability',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(
            '${DateFormat.yMMMd().format(dates.start)} – ${DateFormat.yMMMd().format(dates.end)}',
          ),
          const SizedBox(height: 8),
          if (loading)
            const LinearProgressIndicator()
          else if (error != null)
            AppNotice.error(
              message: error!,
              actionLabel: 'Try again',
              onAction: onRefresh,
            )
          else if (availableRooms != null)
            Semantics(
              liveRegion: true,
              child: Text(
                availableRooms == 0
                    ? 'Sold out for these dates'
                    : '$availableRooms ${availableRooms == 1 ? 'room' : 'rooms'} available for these dates',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          const SizedBox(height: 8),
          const Text(
            'Counts are for the full stay. Confirmed bookings reserve rooms; pending requests do not. Availability is checked again before confirmation.',
          ),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: onChooseDates,
                icon: const Icon(Icons.date_range_outlined),
                label: const Text('Change dates'),
              ),
              TextButton.icon(
                onPressed: loading ? null : onRefresh,
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh availability'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
