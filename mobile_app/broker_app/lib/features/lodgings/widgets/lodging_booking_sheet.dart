import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/lodging_room.dart';
import 'package:broker_app/features/bookings/providers/booking_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../models/lodging_booking_draft.dart';
import '../models/lodging_inventory.dart';
import 'lodging_detail_sections.dart';

/// Checks free rooms for a stay; null when the check failed.
typedef InventoryCheck =
    Future<LodgingInventory?> Function(DateTimeRange dates);

/// Collects dates, rooms, guests and a note, checks availability for the
/// chosen dates and sends the booking request.
class LodgingBookingSheet extends ConsumerStatefulWidget {
  const LodgingBookingSheet({
    super.key,
    required this.lodging,
    required this.dates,
    required this.checkAvailability,
    this.room,
    this.rooms = 1,
  });

  final Lodging lodging;
  final LodgingRoom? room;
  final DateTimeRange dates;
  final int rooms;
  final InventoryCheck checkAvailability;

  @override
  ConsumerState<LodgingBookingSheet> createState() =>
      _LodgingBookingSheetState();
}

class _LodgingBookingSheetState extends ConsumerState<LodgingBookingSheet> {
  late LodgingBookingDraft _draft = LodgingBookingDraft.start(
    widget.lodging,
    room: widget.room,
    checkIn: widget.dates.start,
    checkOut: widget.dates.end,
    rooms: widget.rooms,
  );
  String _notes = '';
  bool _checking = false;
  bool _submitting = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) _check(widget.dates);
    });
  }

  Future<void> _check(DateTimeRange dates) async {
    final request = ++_request;
    setState(() {
      _draft = _draft.withDates(dates.start, dates.end);
      _checking = true;
    });
    final inventory = await widget.checkAvailability(dates);
    if (!mounted || request != _request) return;
    final room = widget.room;
    setState(() {
      _draft = _draft.withAvailability(
        inventory == null
            ? null
            : room == null
            ? inventory.availableRooms
            : inventory.rooms[room.id],
      );
      _checking = false;
    });
  }

  Future<void> _pickDates() async {
    if (_submitting) return;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      confirmText: 'Use dates',
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          inputDecorationTheme: Theme.of(context).inputDecorationTheme.copyWith(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 10,
            ),
            constraints: const BoxConstraints(minHeight: 48),
          ),
          datePickerTheme: Theme.of(context).datePickerTheme.copyWith(
            rangePickerHeaderHeadlineStyle: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(fontSize: 12),
          ),
        ),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    if (!picked.end.isAfter(picked.start)) {
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.warning(
          content: const Text('Choose checkout after check-in.'),
        ),
      );
      return;
    }
    await _check(picked);
  }

  Future<void> _submit() async {
    setState(() => _submitting = true);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final success = await ref
        .read(bookingProvider.notifier)
        .createBooking(_draft.toRequest(notes: _notes));
    if (!mounted) return;
    setState(() => _submitting = false);
    if (success != null) {
      navigator.pop();
      ref.invalidate(myBookingsProvider);
      final available = success.availableRooms;
      messenger.showAppSnackBar(
        AppSnackBar.success(
          content: Text(
            available != null
                ? 'Booking request sent. Rooms are reserved only after confirmation. $available currently available for these dates.'
                : 'Booking request sent.',
          ),
        ),
      );
    } else {
      messenger.showAppSnackBar(
        AppSnackBar.error(
          content: Text(
            ApiErrorHandler.getErrorMessage(ref.read(bookingProvider).error),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    final room = widget.room;
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final nights = draft.nights;
    final available = draft.available;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: 16,
        right: 16,
        top: 16,
      ),
      child: ListView(
        shrinkWrap: true,
        children: [
          Text(
            room != null ? 'Book ${room.name}' : 'Book ${widget.lodging.title}',
            style: textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          ListTile(
            title: const Text('Dates'),
            subtitle: Text(
              '${DateFormat('MMM d').format(draft.checkIn)} - ${DateFormat('MMM d').format(draft.checkOut)} ($nights nights)',
            ),
            trailing: const Icon(Icons.calendar_today),
            onTap: _pickDates,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(
                Icons.meeting_room,
                size: 16,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              if (_checking)
                const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (available != null)
                Text(
                  room == null
                      ? 'Available rooms: $available'
                      : '${room.name}: $available available',
                  style: textTheme.bodyMedium,
                )
              else ...[
                Text(
                  'Could not check availability.',
                  style: textTheme.bodyMedium,
                ),
                TextButton.icon(
                  onPressed: () => _check(
                    DateTimeRange(start: draft.checkIn, end: draft.checkOut),
                  ),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry availability'),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          BookingCounter(
            label: 'Rooms',
            value: draft.rooms,
            onDecrease: draft.canRemoveRoom
                ? () => setState(() => _draft = draft.removeRoom())
                : null,
            onIncrease: draft.canAddRoom
                ? () => setState(() => _draft = draft.addRoom())
                : null,
          ),
          if (draft.soldOut) ...[
            const SizedBox(height: 8),
            Text(
              'No rooms available for the selected dates',
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.error,
                fontWeight: FontWeight.bold,
              ),
            ),
          ] else if (draft.takesAllRooms) ...[
            const SizedBox(height: 8),
            Text(
              'You have selected all available rooms',
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.tertiary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
          BookingCounter(
            label: 'Guests',
            value: draft.guests,
            onDecrease: draft.canRemoveGuest
                ? () => setState(() => _draft = draft.removeGuest())
                : null,
            onIncrease: draft.canAddGuest
                ? () => setState(() => _draft = draft.addGuest())
                : null,
          ),
          TextField(
            onChanged: (value) => _notes = value,
            decoration: const InputDecoration(
              labelText: 'Notes for host (optional)',
              border: OutlineInputBorder(),
            ),
            maxLines: 2,
          ),
          const SizedBox(height: 16),
          if (nights > 0)
            LodgingBookingEstimate(
              rate: draft.rate,
              currency: draft.currency,
              nights: nights,
              rooms: draft.rooms,
            ),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _submitting || _checking || !draft.canSubmit
                  ? null
                  : _submit,
              child: Text(_submitting ? 'Sending request…' : 'Book Now'),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

/// A labelled minus/value/plus stepper.
class BookingCounter extends StatelessWidget {
  const BookingCounter({
    super.key,
    required this.label,
    required this.value,
    this.onDecrease,
    this.onIncrease,
  });

  final String label;
  final int value;
  final VoidCallback? onDecrease, onIncrease;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IconButton.outlined(
              tooltip: 'Fewer ${label.toLowerCase()}',
              onPressed: onDecrease,
              icon: const Icon(Icons.remove),
            ),
            Text('$value', style: Theme.of(context).textTheme.titleMedium),
            IconButton.outlined(
              tooltip: 'More ${label.toLowerCase()}',
              onPressed: onIncrease,
              icon: const Icon(Icons.add),
            ),
          ],
        ),
      ],
    ),
  );
}
