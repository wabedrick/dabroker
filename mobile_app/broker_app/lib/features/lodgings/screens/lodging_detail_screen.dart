// ignore_for_file: unused_field

import 'package:broker_app/core/widgets/rating_dialog.dart';
import 'package:broker_app/core/utils/image_helper.dart';
import 'package:broker_app/core/utils/money_format.dart';
import 'package:broker_app/features/bookings/providers/booking_provider.dart';
import 'package:broker_app/features/lodgings/providers/lodging_list_provider.dart';
import 'package:broker_app/features/lodgings/providers/lodging_reviews_provider.dart';
import 'package:broker_app/features/lodgings/screens/add_lodging_screen.dart';
import 'package:broker_app/features/lodgings/screens/host_lodging_room_list_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'dart:ui';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/lodging_room.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:intl/intl.dart';
import 'package:broker_app/features/lodgings/screens/room_detail_screen.dart';
class LodgingDetailScreen extends ConsumerStatefulWidget {
  const LodgingDetailScreen({
    super.key,
    required this.lodgingId,
    this.initialLodging,
  });

  final String lodgingId;
  final Lodging? initialLodging;

  @override
  ConsumerState<LodgingDetailScreen> createState() =>
      _LodgingDetailScreenState();
}

class _LodgingDetailScreenState extends ConsumerState<LodgingDetailScreen> {
  Lodging? _lodging;
  bool _isLoading = true;
  String? _error;
  int? _availableTonight;
  bool _loadingAvailability = false;
  int _currentImageIndex = 0;
  bool _isDescriptionExpanded = false;

  @override
  void initState() {
    super.initState();
    _lodging = widget.initialLodging;
    _isLoading = _lodging == null;
    _fetchLodging();
  }

  Future<void> _fetchLodging() async {
    try {
      final lodging = await ref
          .read(lodgingRepositoryProvider)
          .fetchLodgingDetail(widget.lodgingId);
      if (mounted) {
        setState(() {
          _lodging = lodging;
          _isLoading = false;
        });
      }

      // Fetch a quick availability estimate for tonight->tomorrow to show a badge
      try {
        setState(() => _loadingAvailability = true);
        final avail = await ref
            .read(lodgingRepositoryProvider)
            .fetchAvailability(
              lodging.id,
              DateTime.now(),
              DateTime.now().add(const Duration(days: 1)),
            );
        if (mounted) setState(() => _availableTonight = avail);
      } catch (_) {
        // ignore errors; badge will show as unknown
      } finally {
        if (mounted) setState(() => _loadingAvailability = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _showRatingDialog(BuildContext context, WidgetRef ref) async {
    if (_lodging == null) return;

    showDialog(
      context: context,
      builder: (context) => RatingDialog(
        onSubmit: (rating, review) async {
          try {
            await ref
                .read(lodgingRepositoryProvider)
                .rateLodging(_lodging!.id, rating.toInt(), review);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Rating submitted successfully')),
              );
              _fetchLodging(); // Refresh to show new rating
            }
          } catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text('Error: $e')));
            }
          }
        },
      ),
    );
  }

  Future<void> _toggleAvailability(bool value) async {
    if (_lodging == null) return;

    try {
      final updatedLodging = await ref
          .read(lodgingRepositoryProvider)
          .updateLodging(_lodging!.id, {'is_available': value});

      setState(() {
        _lodging = updatedLodging;
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            value ? 'Lodging is now available' : 'Lodging is now unavailable',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to update availability: $e')),
      );
    }
  }

  Future<void> _confirmDelete(BuildContext context, String lodgingId) async {
    final colorScheme = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Lodging'),
        content: const Text(
          'Are you sure you want to delete this lodging? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: colorScheme.error),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      // Capture navigator and messenger before the async gap to avoid
      // using the passed BuildContext after awaiting.
      // ignore: use_build_context_synchronously
      final navigator = Navigator.of(context);
      // ignore: use_build_context_synchronously
      final messenger = ScaffoldMessenger.of(context);

      try {
        await ref.read(lodgingListProvider.notifier).deleteLodging(lodgingId);
        if (!mounted) return;
        navigator.pop(); // Return to list
        messenger.showSnackBar(
          const SnackBar(content: Text('Lodging deleted successfully')),
        );
      } catch (e) {
        if (!mounted) return;
        messenger.showSnackBar(
          SnackBar(content: Text('Failed to delete lodging: $e')),
        );
      }
    }
  }

  Future<void> _showBookingDialog(BuildContext context, Lodging lodging, {LodgingRoom? room}) async {
    final user = ref.read(authStateProvider).user;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please login to book a lodging')),
      );
      return;
    }

    final colorScheme = Theme.of(context).colorScheme;

    DateTimeRange? dateRange;
    int guests = 1;
    int rooms = 1;
    final notesController = TextEditingController();

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) {
          int? availableRooms;
          bool checkingAvailability = false;

          final nights = dateRange?.duration.inDays ?? 0;
          final pricePerNight = room?.price ?? lodging.pricePerNight ?? 0;
          final totalPrice = pricePerNight * nights * rooms;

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
                  room != null ? 'Book ${room.name}' : 'Book ${lodging.title}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                ListTile(
                  title: const Text('Dates'),
                  subtitle: Text(
                    dateRange == null
                        ? 'Select dates'
                        : '${DateFormat('MMM d').format(dateRange!.start)} - ${DateFormat('MMM d').format(dateRange!.end)} ($nights nights)',
                  ),
                  trailing: const Icon(Icons.calendar_today),
                  onTap: () async {
                    final picked = await showDateRangePicker(
                      context: context,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (picked != null) {
                      setModalState(() {
                        dateRange = picked;
                        checkingAvailability = true;
                        availableRooms = null;
                      });

                      try {
                        final avail = await ref
                            .read(lodgingRepositoryProvider)
                            .fetchAvailability(
                              lodging.id,
                              picked.start,
                              picked.end,
                            );
                        setModalState(() {
                          availableRooms = avail;
                          checkingAvailability = false;
                        });
                      } catch (_) {
                        setModalState(() {
                          availableRooms = null;
                          checkingAvailability = false;
                        });
                      }
                    }
                  },
                ),
                if (dateRange != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        Icons.meeting_room,
                        size: 16,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      if (checkingAvailability)
                        const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      if (!checkingAvailability && availableRooms != null)
                        Text(
                          'Available rooms: $availableRooms',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      if (!checkingAvailability && availableRooms == null)
                        Text(
                          'Availability not available',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                ListTile(
                  title: const Text('Rooms'),
                  subtitle: Text(
                    '$rooms rooms (Max ${room != null ? ((room.quantity ?? 1) < (availableRooms ?? lodging.totalRooms ?? 1) ? (room.quantity ?? 1) : (availableRooms ?? lodging.totalRooms ?? 1)) : (availableRooms ?? lodging.totalRooms ?? 1)})',
                  ),
                  trailing: Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: colorScheme.outlineVariant),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.remove, size: 20),
                          padding: const EdgeInsets.all(8),
                          constraints: const BoxConstraints(),
                          onPressed: rooms > 1
                              ? () => setModalState(() => rooms--)
                              : null,
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Text('$rooms', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        ),
                        IconButton(
                          icon: const Icon(Icons.add, size: 20),
                          padding: const EdgeInsets.all(8),
                          constraints: const BoxConstraints(),
                          onPressed: (() {
                            final maxRooms = room != null 
                                ? ((room.quantity ?? 1) < (availableRooms ?? lodging.totalRooms ?? 1) ? (room.quantity ?? 1) : (availableRooms ?? lodging.totalRooms ?? 1))
                                : (availableRooms ?? lodging.totalRooms ?? 1);
                            return rooms < maxRooms
                                ? () => setModalState(() => rooms++)
                                : null;
                          })(),
                        ),
                      ],
                    ),
                  ),
                ),
                // Inline availability warning
                if (availableRooms != null) ...[
                  const SizedBox(height: 8),
                  if (availableRooms! <= 0)
                    Text(
                      'No rooms available for the selected dates',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.error,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  if (availableRooms! > 0 && rooms >= (room?.quantity ?? availableRooms!))
                    Text(
                      'You have selected all available rooms',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.tertiary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                ],
                ListTile(
                  title: const Text('Guests'),
                  subtitle: Text('$guests guests'),
                  trailing: Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: colorScheme.outlineVariant),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.remove, size: 20),
                          padding: const EdgeInsets.all(8),
                          constraints: const BoxConstraints(),
                          onPressed: guests > 1
                              ? () => setModalState(() => guests--)
                              : null,
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Text('$guests', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        ),
                        IconButton(
                          icon: const Icon(Icons.add, size: 20),
                          padding: const EdgeInsets.all(8),
                          constraints: const BoxConstraints(),
                          onPressed: guests < ((room?.capacity ?? lodging.maxGuests ?? 1) * rooms)
                              ? () => setModalState(() => guests++)
                              : null,
                        ),
                      ],
                    ),
                  ),
                ),
                TextField(
                  controller: notesController,
                  decoration: const InputDecoration(
                    labelText: 'Notes for host (optional)',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 2,
                ),
                const SizedBox(height: 16),
                if (dateRange != null) ...[
                  if (pricePerNight > 0) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${formatMoney(pricePerNight, lodging.currency, fractionDigits: 0)} × $nights ${nights == 1 ? 'night' : 'nights'}',
                            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                              decoration: TextDecoration.underline,
                            ),
                          ),
                          Text(
                            formatMoney(
                              pricePerNight * nights,
                              lodging.currency,
                              fractionDigits: 0,
                            ),
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ],
                      ),
                    ),
                    if (rooms > 1)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Rooms',
                              style: Theme.of(context).textTheme.bodyLarge,
                            ),
                            Text(
                              '× $rooms',
                              style: Theme.of(context).textTheme.bodyLarge,
                            ),
                          ],
                        ),
                      ),
                    const Divider(),
                  ],
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Service fee (10%)',
                          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            decoration: TextDecoration.underline,
                          ),
                        ),
                        Text(
                          formatMoney(
                            totalPrice * 0.10,
                            lodging.currency,
                            fractionDigits: 0,
                          ),
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                      ],
                    ),
                  ),
                  const Divider(),
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Total (${lodging.currency ?? 'USD'})',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          formatMoney(
                            totalPrice * 1.10,
                            lodging.currency,
                            fractionDigits: 0,
                          ),
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                color: colorScheme.primary,
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Center(
                      child: Text(
                        "You won't be charged yet",
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ],
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed:
                        (dateRange == null ||
                            (availableRooms != null &&
                                (availableRooms! <= 0 ||
                                    rooms > availableRooms!)))
                        ? null
                        : () async {
                            final navigator = Navigator.of(context);
                            final messenger = ScaffoldMessenger.of(context);

                            final success = await ref
                                .read(bookingProvider.notifier)
                                .createBooking({
                                  'lodging_id': lodging.id,
                                  if (room != null) 'lodging_room_id': room.id,
                                  'check_in': dateRange!.start.toIso8601String(),
                                  'check_out': dateRange!.end.toIso8601String(),
                                  'guests_count': guests,
                                  'rooms_count': rooms,
                                  'notes': notesController.text,
                                });

                            navigator.pop();
                            if (success != null) {
                              ref.invalidate(myBookingsProvider);
                              final available = success.availableRooms;
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    available != null
                                        ? 'Booking request sent! $available rooms remaining'
                                        : 'Booking request sent!',
                                  ),
                                ),
                              );
                            } else {
                              final error = ref.read(bookingProvider).error;
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text('Failed to book: $error'),
                                ),
                              );
                            }
                          },
                    child: const Text('Book Now'),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          );
        },
      ),
    );
  }

  IconData _getAmenityIcon(String amenity) {
    final lower = amenity.toLowerCase();
    if (lower.contains('wifi') || lower.contains('internet')) return Icons.wifi;
    if (lower.contains('pool')) return Icons.pool;
    if (lower.contains('parking')) return Icons.local_parking;
    if (lower.contains('gym') || lower.contains('fitness')) {
      return Icons.fitness_center;
    }
    if (lower.contains('ac') || lower.contains('air condition')) {
      return Icons.ac_unit;
    }
    if (lower.contains('tv')) return Icons.tv;
    if (lower.contains('kitchen')) return Icons.kitchen;
    if (lower.contains('washer') || lower.contains('laundry')) {
      return Icons.local_laundry_service;
    }
    return Icons.check_circle_outline;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_error != null || _lodging == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Error')),
        body: Center(child: Text(_error ?? 'Failed to load lodging')),
      );
    }

    final lodging = _lodging!;
    final user = ref.watch(authStateProvider).user;
    final isHost =
        user != null &&
        (lodging.host?.id == user.id || lodging.hostId == user.id);

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 300,
            pinned: true,
            elevation: 0,
            backgroundColor: Theme.of(context).scaffoldBackgroundColor.withAlpha(200),
            leading: Padding(
              padding: const EdgeInsets.all(8.0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                  child: Container(
                    color: Theme.of(context).colorScheme.surface.withAlpha(150),
                    child: const BackButton(),
                  ),
                ),
              ),
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: lodging.media?.isNotEmpty == true
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        PageView.builder(
                          itemCount: lodging.media!.length,
                          onPageChanged: (index) {
                            setState(() {
                              _currentImageIndex = index;
                            });
                          },
                          itemBuilder: (context, index) {
                            final image = Image.network(
                              ImageHelper.fixUrl(lodging.media![index].url),
                              fit: BoxFit.cover,
                            );
                            if (index == 0) {
                              return Hero(
                                tag: 'lodging_image_${lodging.id}',
                                child: image,
                              );
                            }
                            return image;
                          },
                        ),
                        // Top gradient for back button visibility
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: 120,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.black.withAlpha(150),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                        ),
                        // Bottom gradient for indicator visibility
                        Positioned(
                          bottom: 0,
                          left: 0,
                          right: 0,
                          height: 80,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.bottomCenter,
                                end: Alignment.topCenter,
                                colors: [
                                  Colors.black.withAlpha(150),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 16,
                          left: 16,
                          child: InkWell(
                            onTap: () {
                              // Could open full-screen gallery, but keeping simple for now
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.surface,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.black12),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.grid_view, size: 16),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Show all photos',
                                    style: TextStyle(
                                      color: Theme.of(context).colorScheme.onSurface,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 16,
                          right: 16,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withAlpha(150),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '${_currentImageIndex + 1} / ${lodging.media!.length}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  : Container(
                      color: colorScheme.surfaceContainerHighest,
                      child: Icon(
                        Icons.hotel,
                        size: 64,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
            ),
            actions: [
              if (isHost) ...[
                IconButton(
                  icon: Icon(
                    lodging.isAvailable == true
                        ? Icons.visibility
                        : Icons.visibility_off,
                  ),
                  onPressed: () =>
                      _toggleAvailability(!(lodging.isAvailable ?? true)),
                ),
                IconButton(
                  icon: const Icon(Icons.meeting_room),
                  tooltip: 'Manage Rooms',
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => HostLodgingRoomListScreen(lodging: lodging),
                      ),
                    );
                    _fetchLodging();
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.edit),
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            AddLodgingScreen(lodging: lodging),
                      ),
                    );
                    _fetchLodging();
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.delete),
                  onPressed: () => _confirmDelete(context, lodging.id),
                ),
              ],
            ],
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Hero(
                          tag: 'lodging_title_${lodging.id}',
                          child: Material(
                            color: Colors.transparent,
                            child: Text(
                              lodging.title,
                              style: Theme.of(context).textTheme.headlineMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    fontFamily: 'DM Serif Display',
                                    height: 1.2,
                                    letterSpacing: -0.5,
                                  ),
                            ),
                          ),
                        ),
                      ),
                      if (lodging.pricePerNight != null)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              formatMoney(
                                lodging.pricePerNight,
                                lodging.currency,
                                fractionDigits: 0,
                              ),
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(
                                    color: colorScheme.primary,
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),
                            Text(
                              'per night',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.star, color: Colors.amber, size: 20),
                      const SizedBox(width: 4),
                      Text(
                        lodging.averageRating.toStringAsFixed(1),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        ' (${lodging.ratingsCount} reviews)',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const Spacer(),
                      if (!isHost)
                        TextButton.icon(
                          onPressed: () => _showRatingDialog(context, ref),
                          icon: const Icon(Icons.star_outline, size: 18),
                          label: const Text('Rate'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        Icons.location_on,
                        size: 16,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${lodging.city}, ${lodging.country}',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        Icons.hotel,
                        size: 16,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${lodging.totalRooms ?? 1} Rooms • ${lodging.maxGuests ?? 1} Guests/room',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  _SectionTitle(title: 'Description'),
                  const SizedBox(height: 8),
                  if (lodging.description != null && lodging.description!.isNotEmpty)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          lodging.description!,
                          style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.5),
                          maxLines: _isDescriptionExpanded ? null : 4,
                          overflow: _isDescriptionExpanded ? TextOverflow.visible : TextOverflow.fade,
                        ),
                        if (!_isDescriptionExpanded && lodging.description!.length > 150)
                          InkWell(
                            onTap: () => setState(() => _isDescriptionExpanded = true),
                            child: Padding(
                              padding: const EdgeInsets.only(top: 8.0),
                              child: Row(
                                children: [
                                  Text(
                                    'Show more',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      decoration: TextDecoration.underline,
                                      color: colorScheme.primary,
                                    ),
                                  ),
                                  Icon(Icons.keyboard_arrow_down, size: 18, color: colorScheme.primary),
                                ],
                              ),
                            ),
                          ),
                      ],
                    )
                  else
                    Text(
                      'No description available',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  const SizedBox(height: 24),
                  if (lodging.latitude != null &&
                      lodging.longitude != null) ...[
                    _SectionTitle(title: 'Where you\'ll be'),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 200,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: FlutterMap(
                          options: MapOptions(
                            initialCenter: LatLng(
                              lodging.latitude!,
                              lodging.longitude!,
                            ),
                            initialZoom: 13,
                          ),
                          children: [
                            TileLayer(
                              urlTemplate:
                                  'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName: 'com.example.broker_app',
                            ),
                            MarkerLayer(
                              markers: [
                                Marker(
                                  point: LatLng(
                                    lodging.latitude!,
                                    lodging.longitude!,
                                  ),
                                  width: 40,
                                  height: 40,
                                  child: Icon(
                                    Icons.location_on,
                                    color: colorScheme.primary,
                                    size: 40,
                                  ),
                                ),
                              ],
                            ),
                            RichAttributionWidget(
                              attributions: const [
                                TextSourceAttribution(
                                  '© OpenStreetMap contributors',
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                  if (lodging.amenities?.isNotEmpty == true) ...[
                    const Divider(height: 48),
                    _SectionTitle(title: 'What this place offers'),
                    const SizedBox(height: 16),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        childAspectRatio: 4,
                        mainAxisSpacing: 16,
                        crossAxisSpacing: 16,
                      ),
                      itemCount: lodging.amenities!.length,
                      itemBuilder: (context, index) {
                        final amenity = lodging.amenities![index];
                        return Row(
                          children: [
                            Icon(
                              _getAmenityIcon(amenity),
                              size: 24,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                amenity,
                                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (lodging.rooms?.isNotEmpty == true) ...[
                    _SectionTitle(title: 'Available Rooms'),
                    const SizedBox(height: 16),
                    ...lodging.rooms!.map((room) {
                      return Card(
                        margin: const EdgeInsets.only(bottom: 16),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => RoomDetailScreen(
                                  room: room,
                                  onBookPressed: isHost ? null : () => _showBookingDialog(context, lodging, room: room),
                                ),
                              ),
                            );
                          },
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                            if (room.media != null && room.media!.isNotEmpty)
                              AspectRatio(
                                aspectRatio: 16 / 9,
                                child: Image.network(
                                  ImageHelper.fixUrl(room.media!.first.url),
                                  fit: BoxFit.cover,
                                ),
                              ),
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    room.name,
                                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    '${formatMoney(room.price, room.currency)} / night',
                                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                      color: colorScheme.primary,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  if (room.capacity != null) ...[
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        const Icon(Icons.person, size: 16, color: Colors.grey),
                                        const SizedBox(width: 4),
                                        Text('Sleeps ${room.capacity}', style: const TextStyle(color: Colors.grey)),
                                      ],
                                    ),
                                  ],
                                  if (room.description != null && room.description!.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      room.description!,
                                      style: Theme.of(context).textTheme.bodyMedium,
                                    ),
                                  ],
                                  if (room.features != null && room.features!.isNotEmpty) ...[
                                    const SizedBox(height: 12),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: room.features!.map((feature) {
                                        return Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: colorScheme.surfaceContainerHighest,
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            feature,
                                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                              color: colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ],
                                  if (!isHost) ...[
                                    const SizedBox(height: 16),
                                    SizedBox(
                                      width: double.infinity,
                                      child: OutlinedButton(
                                        onPressed: () => _showBookingDialog(context, lodging, room: room),
                                        style: OutlinedButton.styleFrom(
                                          side: BorderSide(color: colorScheme.primary),
                                        ),
                                        child: const Text('Book this Room'),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                        ),
                      );
                    }),
                    const SizedBox(height: 24),
                  ],
                  Wrap(spacing: 8, children: [
                    if (lodging.identityChecks?.physicallyInspected == true)
                      const Chip(label: Text('Physically inspected')),
                    if (lodging.identityChecks?.identityVerified == true)
                      const Chip(label: Text('Listing manager identity verified')),
                    if (lodging.identityChecks?.organizationVerified == true)
                      const Chip(label: Text('Owning organization verified')),
                    if (lodging.ownershipEvidenceReviewed)
                      const Chip(label: Text('Ownership evidence reviewed')),
                  ]),
                  if (lodging.host != null) ...[
                    const Divider(height: 48),
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: colorScheme.primaryContainer,
                          child: Text(
                            lodging.host!.name.isEmpty ? '?' : lodging.host!.name[0].toUpperCase(),
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Hosted by ${lodging.host!.name}',
                                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (lodging.host!.isSuperhost) ...[
                      const SizedBox(height: 16),
                      Row(
                      children: [
                        Icon(Icons.military_tech, color: colorScheme.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${lodging.host!.name} is a Superhost. Superhosts are experienced, highly rated hosts who are committed to providing great stays for guests.',
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                      ),
                    ],
                  ],
                  const Divider(height: 48),
                  _SectionTitle(title: 'Reviews'),
                  const SizedBox(height: 16),
                  if (lodging.averageRating > 0) ...[
                    Row(
                      children: [
                        const Icon(Icons.star, size: 20, color: Colors.amber),
                        const SizedBox(width: 8),
                        Text(
                          '${lodging.averageRating.toStringAsFixed(1)} • ${lodging.ratingsCount} reviews',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],
                  // Real Reviews
                  Consumer(
                    builder: (context, ref, child) {
                      final reviewsAsync = ref.watch(lodgingReviewsProvider(lodging.id));
                      
                      return reviewsAsync.when(
                        data: (reviews) {
                          if (reviews.isEmpty) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(vertical: 24),
                              child: Text('No reviews yet. Be the first to review!'),
                            );
                          }
                          
                          return SizedBox(
                            height: 180,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: reviews.length,
                              separatorBuilder: (_, __) => const SizedBox(width: 16),
                              itemBuilder: (context, index) {
                                final review = reviews[index];
                                final reviewerName = review.user?.name ?? 'Anonymous';
                                final reviewerInitial = reviewerName.isNotEmpty ? reviewerName[0].toUpperCase() : '?';
                                final dateText = review.createdAt != null 
                                  ? '${review.createdAt!.year}-${review.createdAt!.month.toString().padLeft(2, '0')}-${review.createdAt!.day.toString().padLeft(2, '0')}' 
                                  : 'Recently';
                                  
                                return Container(
                                  width: 280,
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    border: Border.all(color: colorScheme.outlineVariant.withAlpha(100)),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 16,
                                            backgroundColor: colorScheme.secondaryContainer,
                                            child: Text(
                                              reviewerInitial,
                                              style: TextStyle(
                                                color: colorScheme.onSecondaryContainer,
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        reviewerName,
                                                        style: const TextStyle(fontWeight: FontWeight.bold),
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                      ),
                                                    ),
                                                    Row(
                                                      children: [
                                                        const Icon(Icons.star_rounded, size: 14, color: Colors.amber),
                                                        const SizedBox(width: 4),
                                                        Text(
                                                          '${review.rating}',
                                                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                                            fontWeight: FontWeight.bold,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ],
                                                ),
                                                Text(
                                                  dateText,
                                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                                    color: colorScheme.onSurfaceVariant,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),
                                      Expanded(
                                        child: Text(
                                          (review.review == null || review.review!.trim().isEmpty) ? 'No comment provided.' : review.review!,
                                          maxLines: 4,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                            fontStyle: (review.review == null || review.review!.trim().isEmpty) ? FontStyle.italic : null,
                                            color: (review.review == null || review.review!.trim().isEmpty) ? colorScheme.onSurfaceVariant : null,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          );
                        },
                        loading: () => const SizedBox(
                          height: 180,
                          child: Center(child: CircularProgressIndicator()),
                        ),
                        error: (error, stack) => SizedBox(
                          height: 180,
                          child: Center(
                            child: Text(
                              'Could not load reviews',
                              style: TextStyle(color: colorScheme.error),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 24),
                  const SizedBox(height: 80), // Space for bottom button
                ],
              ),
            ),
          ),
        ],
      ),
      bottomSheet: !isHost
          ? Container(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(
                  top: BorderSide(color: colorScheme.outlineVariant.withAlpha(50)),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha(10),
                    blurRadius: 10,
                    offset: const Offset(0, -5),
                  ),
                ],
              ),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (lodging.pricePerNight != null) ...[
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  formatMoney(
                                    lodging.pricePerNight,
                                    lodging.currency,
                                    fractionDigits: 0,
                                  ),
                                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'night',
                                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                            if (lodging.averageRating > 0)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  '★ ${lodging.averageRating.toStringAsFixed(2)}',
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                ),
                              ),
                          ] else
                            Text(
                              'Price unavailable',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                        ],
                      ),
                      FilledButton(
                        onPressed: () => _showBookingDialog(context, lodging),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Text(
                          'Reserve',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : null,
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: Theme.of(
        context,
      ).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
            fontFamily: 'DM Serif Display',
            letterSpacing: -0.5,
          ),
    );
  }
}
