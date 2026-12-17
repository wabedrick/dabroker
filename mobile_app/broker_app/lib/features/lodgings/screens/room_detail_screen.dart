import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/core/utils/image_helper.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/widgets/listing_detail_gallery.dart';
import 'package:broker_app/core/widgets/listing_detail_widgets.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/lodging_room.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/stay_price_estimate.dart';
import '../models/lodging_detail_facts.dart';
import '../widgets/lodging_detail_sections.dart';

class RoomDetailScreen extends StatefulWidget {
  const RoomDetailScreen({
    super.key,
    required this.room,
    this.onBookPressed,
    this.availabilityLabel,
    this.lodging,
    this.initialDates,
    this.availableRooms,
    this.loadAvailability,
    this.onReserveStay,
  });
  final LodgingRoom room;
  final Lodging? lodging;
  final VoidCallback? onBookPressed;
  final String? availabilityLabel;
  final DateTimeRange? initialDates;
  final int? availableRooms;
  final Future<int?> Function(DateTimeRange)? loadAvailability;
  final Future<void> Function(DateTimeRange, int)? onReserveStay;
  @override
  State<RoomDetailScreen> createState() => _RoomDetailState();
}

class _RoomDetailState extends State<RoomDetailScreen> {
  late DateTimeRange _dates;
  int _rooms = 1, _version = 0;
  int? _available;
  bool _loading = false, _busy = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    final today = DateUtils.dateOnly(DateTime.now());
    final proposed = widget.initialDates;
    _dates =
        proposed != null &&
            !proposed.start.isBefore(today) &&
            proposed.end.isAfter(proposed.start)
        ? proposed
        : DateTimeRange(
            start: today,
            end: DateTime(today.year, today.month, today.day + 1),
          );
    _available = widget.availableRooms;
    if (widget.loadAvailability != null) _refresh();
  }

  Future<void> _refresh() async {
    if (widget.loadAvailability == null) return;
    final version = ++_version;
    setState(() {
      _loading = true;
      _available = null;
      _error = null;
    });
    try {
      final available = await widget.loadAvailability!(_dates);
      if (!mounted || version != _version) return;
      setState(() {
        _available = available;
        _loading = false;
        if (available == null) {
          _error = 'Could not check this room type. Please try again.';
        }
        if (available != null && available > 0 && _rooms > available) {
          _rooms = available;
        }
      });
    } catch (error) {
      if (!mounted || version != _version) return;
      setState(() {
        _loading = false;
        _error = ApiErrorHandler.getErrorMessage(error);
      });
    }
  }

  Future<void> _pickDates() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDateRangePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      initialDateRange: _dates,
    );
    if (!mounted || picked == null) return;
    if (!picked.end.isAfter(picked.start)) {
      setState(() => _error = 'Choose checkout after check-in.');
      return;
    }
    setState(() {
      _dates = picked;
      _available = null;
      _error = null;
    });
    await _refresh();
  }

  Future<void> _book() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (widget.onReserveStay != null) {
        await widget.onReserveStay!(_dates, _rooms);
        if (mounted) await _refresh();
      } else {
        widget.onBookPressed?.call();
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = ApiErrorHandler.getErrorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    final lodging = widget.lodging;
    final rate = room.price ?? lodging?.pricePerNight;
    final currency = room.currency ?? lodging?.currency;
    final nights = StayPriceEstimate.nightsBetween(_dates.start, _dates.end);
    final estimate = rate == null
        ? null
        : StayPriceEstimate(rate: rate, nights: nights, rooms: _rooms);
    final hasBooking =
        widget.onReserveStay != null || widget.onBookPressed != null;
    final canBook =
        !_busy &&
        !_loading &&
        room.isAvailable != false &&
        (estimate?.fitsBookingLimit ?? true) &&
        (widget.onReserveStay == null ||
            (_available != null && _available! >= _rooms));
    String supplied(String? value) =>
        value?.trim().isNotEmpty == true ? value! : 'Not provided by the host';
    return Scaffold(
      appBar: AppBar(title: Text(room.name)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListingDetailGallery(
                  heroTag: 'lodging_room_${room.id}',
                  images:
                      room.media
                          ?.map((m) => ImageHelper.fixUrl(m.url))
                          .where((url) => url.isNotEmpty)
                          .toList() ??
                      const [],
                ),
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListingDetailHeader(
                        title: room.name,
                        category: 'ROOM',
                        price: rate == null
                            ? 'Price on request'
                            : detailMoney(rate, currency),
                        caption: 'Per room, per night · excluding taxes',
                      ),
                      if (lodging != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          'At ${lodging.title}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          [lodging.city, lodging.country]
                              .whereType<String>()
                              .where((s) => s.trim().isNotEmpty)
                              .join(', '),
                        ),
                      ],
                      ListingDetailSection(
                        title: 'Room overview',
                        child: ListingDetailFacts(
                          facts: [
                            (
                              label: 'Room type',
                              value: supplied(room.roomType),
                            ),
                            (label: 'Bed type', value: supplied(room.bedType)),
                            (
                              label: 'Guests per room',
                              value: room.capacity == null
                                  ? 'Not provided by the host'
                                  : '${room.capacity}',
                            ),
                            (
                              label: 'Total rooms of this type',
                              value: room.quantity == null
                                  ? 'Not provided by the host'
                                  : '${room.quantity}',
                            ),
                          ],
                        ),
                      ),
                      ListingDetailSection(
                        title: 'About this room',
                        child: Text(supplied(room.description)),
                      ),
                      ListingDetailSection(
                        title: 'Room Features',
                        child: room.features?.isNotEmpty == true
                            ? ListingFeatureList(features: room.features!)
                            : const Text(
                                'The host has not listed room-specific features. Confirm anything essential before booking.',
                              ),
                      ),
                      ListingDetailSection(
                        title: 'Plan your stay',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _busy ? null : _pickDates,
                              icon: const Icon(Icons.date_range_outlined),
                              label: const Text('Select stay dates'),
                            ),
                            Text(
                              '${DateFormat.yMMMd().format(_dates.start)} – ${DateFormat.yMMMd().format(_dates.end)} · $nights ${nights == 1 ? 'night' : 'nights'}',
                            ),
                            const SizedBox(height: 12),
                            const Text('Number of rooms'),
                            Wrap(
                              spacing: 12,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                IconButton.outlined(
                                  tooltip: 'Fewer rooms',
                                  onPressed: _busy || _rooms <= 1
                                      ? null
                                      : () => setState(() => _rooms--),
                                  icon: const Icon(Icons.remove),
                                ),
                                Text(
                                  '$_rooms',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                IconButton.outlined(
                                  tooltip: 'More rooms',
                                  onPressed:
                                      _busy ||
                                          _loading ||
                                          _rooms >=
                                              (_available ?? room.quantity ?? 1)
                                      ? null
                                      : () => setState(() => _rooms++),
                                  icon: const Icon(Icons.add),
                                ),
                              ],
                            ),
                            if (room.capacity != null)
                              Text(
                                'Up to ${room.capacity! * _rooms} guests in $_rooms ${_rooms == 1 ? 'room' : 'rooms'}',
                              ),
                          ],
                        ),
                      ),
                      ListingDetailSection(
                        title: 'Availability for your dates',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_loading)
                              const LinearProgressIndicator()
                            else if (_error != null)
                              AppNotice.error(message: _error!)
                            else
                              Text(
                                room.isAvailable == false
                                    ? 'This room type is unavailable for booking.'
                                    : _available != null
                                    ? '${_available!} ${_available == 1 ? 'room' : 'rooms'} available for these dates'
                                    : widget.loadAvailability == null
                                    ? (widget.availabilityLabel ??
                                          'Availability is confirmed after you select dates when booking.')
                                    : 'Availability is not yet confirmed.',
                              ),
                            if (widget.loadAvailability != null)
                              TextButton.icon(
                                onPressed: _loading || _busy ? null : _refresh,
                                icon: const Icon(Icons.refresh),
                                label: const Text('Refresh availability'),
                              ),
                          ],
                        ),
                      ),
                      if (rate != null)
                        LodgingBookingEstimate(
                          rate: rate,
                          currency: currency,
                          nights: nights,
                          rooms: _rooms,
                        )
                      else
                        const AppNotice(
                          message:
                              'Ask the host for the nightly room rate before arranging your stay.',
                        ),
                      if (lodging?.amenities?.isNotEmpty == true)
                        ListingDetailSection(
                          title: 'Shared lodging amenities',
                          child: ListingFeatureList(
                            features: lodging!.amenities!,
                          ),
                        ),
                      ListingDetailSection(
                        title: 'Stay rules',
                        child: lodging?.rules?.isNotEmpty == true
                            ? ListingFeatureList(features: lodging!.rules!)
                            : const Text(
                                'No stay rules have been provided. Confirm arrival arrangements and policies with the host.',
                              ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: !hasBooking
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  onPressed: canBook ? _book : null,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  child: Text(_busy ? 'Opening booking…' : 'Book this Room'),
                ),
              ),
            ),
    );
  }
}
