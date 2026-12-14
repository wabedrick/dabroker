import 'dart:async';
import '../models/lodging_inventory.dart';
import '../models/stay_price_estimate.dart';
import '../widgets/lodging_inventory_panel.dart';
import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/widgets/listing_detail_gallery.dart';
import 'package:broker_app/core/widgets/listing_detail_widgets.dart';
import 'package:broker_app/features/saved_listings/widgets/saved_listing_button.dart';
import 'package:broker_app/features/lodgings/widgets/lodging_reservation_bar.dart';
import 'package:broker_app/features/lodgings/widgets/lodging_detail_sections.dart';
import 'package:broker_app/core/widgets/rating_dialog.dart';
import 'package:broker_app/core/utils/image_helper.dart';
import 'package:broker_app/features/bookings/providers/booking_provider.dart';
import 'package:broker_app/features/lodgings/providers/lodging_list_provider.dart';
import 'package:broker_app/features/lodgings/screens/add_lodging_screen.dart';
import 'package:broker_app/features/lodgings/screens/host_lodging_room_list_screen.dart';
import 'package:flutter/material.dart';
import 'package:broker_app/core/maps/listing_location_map.dart';
import 'package:broker_app/core/maps/map_support.dart';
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

class _LodgingDetailScreenState extends ConsumerState<LodgingDetailScreen>
    with WidgetsBindingObserver {
  Lodging? _lodging;
  bool _isLoading = true;
  String? _error;
  bool _isDescriptionExpanded = false;
  int _fetchVersion = 0;
  bool _bookingOpen = false;
  late DateTimeRange _inventoryDates;
  LodgingInventory? _inventory;
  String? _inventoryError;
  bool _inventoryLoading = false;
  int _inventoryVersion = 0;
  Timer? _inventoryTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final browse = ref.read(lodgingListProvider);
    final today = DateUtils.dateOnly(DateTime.now());
    final start = browse.checkIn != null && !browse.checkIn!.isBefore(today)
        ? browse.checkIn!
        : today;
    _inventoryDates = DateTimeRange(
      start: start,
      end: browse.checkOut != null && browse.checkOut!.isAfter(start)
          ? browse.checkOut!
          : start.add(const Duration(days: 1)),
    );
    _startInventoryTimer();
    _lodging = widget.initialLodging;
    _isLoading = _lodging == null;
    _fetchLodging();
  }

  void _startInventoryTimer() {
    _inventoryTimer?.cancel();
    _inventoryTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted &&
          ModalRoute.of(context)?.isCurrent == true &&
          !_inventoryLoading &&
          _lodging != null) {
        _loadInventory();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startInventoryTimer();
      if (_lodging != null) _loadInventory();
    } else {
      _inventoryTimer?.cancel();
    }
  }

  @override
  void dispose() {
    _inventoryTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _loadInventory() async {
    final version = ++_inventoryVersion;
    final dates = _inventoryDates;
    setState(() {
      _inventoryLoading = true;
      _inventory = null;
      _inventoryError = null;
    });
    try {
      final inventory = await ref
          .read(lodgingRepositoryProvider)
          .fetchInventory(widget.lodgingId, dates.start, dates.end);
      if (!mounted || version != _inventoryVersion) return;
      setState(() {
        _inventory = inventory;
        _inventoryLoading = false;
      });
    } catch (error) {
      if (!mounted || version != _inventoryVersion) return;
      setState(() {
        _inventoryError = ApiErrorHandler.getErrorMessage(error);
        _inventoryLoading = false;
      });
    }
  }

  Future<void> _chooseInventoryDates() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDateRangePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      initialDateRange: _inventoryDates,
    );
    if (!mounted || picked == null || !picked.end.isAfter(picked.start)) return;
    setState(() => _inventoryDates = picked);
    await _loadInventory();
  }

  Future<void> _fetchLodging() async {
    if (!mounted) return;
    final version = ++_fetchVersion;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final lodging = await ref
          .read(lodgingRepositoryProvider)
          .fetchLodgingDetail(widget.lodgingId);
      if (!mounted || version != _fetchVersion) return;
      setState(() {
        _lodging = lodging;
        _error = null;
        _isLoading = false;
      });
      unawaited(_loadInventory());
    } catch (e) {
      if (mounted && version == _fetchVersion) {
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
              ScaffoldMessenger.of(context).showAppSnackBar(
                AppSnackBar.success(content: const Text("Rating submitted.")),
              );
              _fetchLodging(); // Refresh to show new rating
            }
          } catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showAppSnackBar(
                AppSnackBar.error(
                  content: Text(ApiErrorHandler.getErrorMessage(e)),
                ),
              );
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

      if (!mounted) return;
      _fetchVersion++;
      setState(() {
        _isLoading = false;
        _error = null;
        _lodging = updatedLodging;
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.success(
          content: Text(
            value ? 'Lodging is now available' : 'Lodging is now unavailable',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.error(content: Text(ApiErrorHandler.getErrorMessage(e))),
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
        messenger.showAppSnackBar(
          AppSnackBar.success(content: const Text("Lodging deleted.")),
        );
      } catch (e) {
        if (!mounted) return;
        messenger.showAppSnackBar(
          AppSnackBar.error(content: Text(ApiErrorHandler.getErrorMessage(e))),
        );
      }
    }
  }

  Future<void> _showBookingDialog(
    BuildContext context,
    Lodging lodging, {
    LodgingRoom? room,
    DateTimeRange? initialDates,
    int initialRooms = 1,
  }) async {
    if (_bookingOpen || !mounted) return;
    final user = ref.read(authStateProvider).user;
    if (user == null) {
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.info(content: const Text("Sign in to request a booking.")),
      );
      return;
    }

    final colorScheme = Theme.of(context).colorScheme;

    DateTimeRange? dateRange = initialDates ?? _inventoryDates;
    int guests = 1;
    int rooms = initialRooms < 1 ? 1 : initialRooms;
    String notes = '';
    int? availableRooms;
    bool checkingAvailability = false;
    _bookingOpen = true;
    bool sheetOpen = true;
    bool submitting = false;
    int availabilityRequest = 0;
    bool initialAvailabilityScheduled = false;

    Future<void> checkAvailability(
      DateTimeRange picked,
      StateSetter setModalState,
    ) async {
      final request = ++availabilityRequest;
      ++_inventoryVersion;
      setState(() {
        _inventoryDates = picked;
        _inventory = null;
        _inventoryError = null;
        _inventoryLoading = true;
      });
      setModalState(() {
        dateRange = picked;
        checkingAvailability = true;
        availableRooms = null;
      });
      try {
        final inventory = await ref
            .read(lodgingRepositoryProvider)
            .fetchInventory(lodging.id, picked.start, picked.end);
        if (!sheetOpen || !mounted || request != availabilityRequest) return;
        final available = room == null
            ? inventory.availableRooms
            : inventory.rooms[room.id];
        setState(() {
          _inventory = inventory;
          _inventoryLoading = false;
        });
        setModalState(() {
          availableRooms = available;
          checkingAvailability = false;
          if (available != null && available > 0 && rooms > available) {
            rooms = available;
          }
          final maxGuests = (room?.capacity ?? lodging.maxGuests ?? 1) * rooms;
          if (guests > maxGuests) guests = maxGuests;
        });
      } catch (_) {
        if (!sheetOpen || !mounted || request != availabilityRequest) return;
        setState(() {
          _inventoryLoading = false;
          _inventoryError = 'Could not check availability. Please try again.';
        });
        setModalState(() {
          availableRooms = null;
          checkingAvailability = false;
        });
      }
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) {
          if (!initialAvailabilityScheduled) {
            initialAvailabilityScheduled = true;
            Future.microtask(() {
              if (sheetOpen && mounted) {
                checkAvailability(dateRange!, setModalState);
              }
            });
          }
          final nights = dateRange == null
              ? 0
              : StayPriceEstimate.nightsBetween(
                  dateRange!.start,
                  dateRange!.end,
                );
          final pricePerNight = room?.price ?? lodging.pricePerNight ?? 0;
          final fitsPriceLimit =
              nights < 1 ||
              StayPriceEstimate(
                rate: pricePerNight,
                nights: nights,
                rooms: rooms,
              ).fitsBookingLimit;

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
                    if (submitting) return;
                    final picked = await showDateRangePicker(
                      context: context,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                      confirmText: 'Use dates',
                      builder: (context, child) => Theme(
                        data: Theme.of(context).copyWith(
                          inputDecorationTheme: Theme.of(context)
                              .inputDecorationTheme
                              .copyWith(
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 10,
                                ),
                                constraints: const BoxConstraints(
                                  minHeight: 48,
                                ),
                              ),
                          datePickerTheme: Theme.of(context).datePickerTheme
                              .copyWith(
                                rangePickerHeaderHeadlineStyle: Theme.of(
                                  context,
                                ).textTheme.bodyMedium?.copyWith(fontSize: 12),
                              ),
                        ),
                        child: child!,
                      ),
                    );
                    if (picked != null && sheetOpen && mounted) {
                      if (!picked.end.isAfter(picked.start)) {
                        ScaffoldMessenger.of(this.context).showAppSnackBar(
                          AppSnackBar.warning(
                            content: const Text(
                              'Choose checkout after check-in.',
                            ),
                          ),
                        );
                        return;
                      }
                      await checkAvailability(picked, setModalState);
                    }
                  },
                ),
                if (dateRange != null) ...[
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
                      if (checkingAvailability)
                        const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      if (!checkingAvailability && availableRooms != null)
                        Text(
                          room == null
                              ? 'Available rooms: $availableRooms'
                              : '${room.name}: $availableRooms available',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      if (!checkingAvailability && availableRooms == null)
                        Text(
                          'Could not check availability.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      if (!checkingAvailability && availableRooms == null)
                        TextButton.icon(
                          onPressed: () =>
                              checkAvailability(dateRange!, setModalState),
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry availability'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                _BookingCounter(
                  label: 'Rooms',
                  value: rooms,
                  onDecrease: rooms > 1
                      ? () => setModalState(() {
                          rooms--;
                          final maxGuests =
                              (room?.capacity ?? lodging.maxGuests ?? 1) *
                              rooms;
                          if (guests > maxGuests) guests = maxGuests;
                        })
                      : null,
                  onIncrease:
                      rooms <
                          (room == null
                              ? (availableRooms ?? lodging.totalRooms ?? 1)
                              : ((room.quantity ?? 1) <
                                        (availableRooms ??
                                            lodging.totalRooms ??
                                            1)
                                    ? (room.quantity ?? 1)
                                    : (availableRooms ??
                                          lodging.totalRooms ??
                                          1)))
                      ? () => setModalState(() => rooms++)
                      : null,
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
                  if (availableRooms! > 0 && rooms >= availableRooms!)
                    Text(
                      'You have selected all available rooms',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.tertiary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                ],
                _BookingCounter(
                  label: 'Guests',
                  value: guests,
                  onDecrease: guests > 1
                      ? () => setModalState(() => guests--)
                      : null,
                  onIncrease:
                      guests <
                          ((room?.capacity ?? lodging.maxGuests ?? 1) * rooms)
                      ? () => setModalState(() => guests++)
                      : null,
                ),
                TextField(
                  onChanged: (value) => notes = value,
                  decoration: const InputDecoration(
                    labelText: 'Notes for host (optional)',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 2,
                ),
                const SizedBox(height: 16),
                if (dateRange != null && nights > 0)
                  LodgingBookingEstimate(
                    rate: pricePerNight,
                    currency: room?.currency ?? lodging.currency,
                    nights: nights,
                    rooms: rooms,
                  ),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed:
                        (dateRange == null ||
                            submitting ||
                            nights < 1 ||
                            !fitsPriceLimit ||
                            checkingAvailability ||
                            availableRooms == null ||
                            (availableRooms != null &&
                                (availableRooms! <= 0 ||
                                    rooms > availableRooms!)))
                        ? null
                        : () async {
                            setModalState(() => submitting = true);
                            final navigator = Navigator.of(context);
                            final messenger = ScaffoldMessenger.of(context);

                            final success = await ref
                                .read(bookingProvider.notifier)
                                .createBooking({
                                  'lodging_id': lodging.id,
                                  if (room != null) 'lodging_room_id': room.id,
                                  'check_in': dateRange!.start
                                      .toIso8601String(),
                                  'check_out': dateRange!.end.toIso8601String(),
                                  'guests_count': guests,
                                  'rooms_count': rooms,
                                  'notes': notes,
                                });

                            if (!sheetOpen || !mounted) return;
                            setModalState(() => submitting = false);
                            if (success != null) {
                              navigator.pop();
                              ref.invalidate(myBookingsProvider);
                              final available = success.availableRooms;
                              messenger.showAppSnackBar(
                                AppSnackBar.success(
                                  content: Text(
                                    available != null
                                        ? "Booking request sent. Rooms are reserved only after confirmation. $available currently available for these dates."
                                        : "Booking request sent.",
                                  ),
                                ),
                              );
                            } else {
                              final error = ref.read(bookingProvider).error;
                              messenger.showAppSnackBar(
                                AppSnackBar.error(
                                  content: Text(
                                    ApiErrorHandler.getErrorMessage(error),
                                  ),
                                ),
                              );
                            }
                          },
                    child: Text(submitting ? 'Sending request…' : 'Book Now'),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          );
        },
      ),
    ).whenComplete(() {
      sheetOpen = false;
      _bookingOpen = false;
      if (mounted) unawaited(_loadInventory());
    });
  }

  Future<void> _manageLodging(String action, Lodging lodging) async {
    switch (action) {
      case 'availability':
        await _toggleAvailability(!(lodging.isAvailable ?? true));
        break;
      case 'rooms':
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => HostLodgingRoomListScreen(lodging: lodging),
          ),
        );
        if (mounted) await _fetchLodging();
        break;
      case 'edit':
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => AddLodgingScreen(lodging: lodging),
          ),
        );
        if (mounted) await _fetchLodging();
        break;
      case 'delete':
        await _confirmDelete(context, lodging.id);
        break;
    }
  }

  Widget _locationMap(Lodging lodging) => ListingLocationMap(
    latitude: lodging.latitude,
    longitude: lodging.longitude,
    title: lodging.title,
  );

  @override
  Widget build(BuildContext context) {
    if (_isLoading && _lodging == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Lodging details')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_lodging == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Lodging details')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_outlined, size: 40),
                const SizedBox(height: 12),
                const Text('Could not load this lodging. Please try again.'),
                TextButton(
                  onPressed: _fetchLodging,
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final lodging = _lodging!;
    final user = ref.watch(authStateProvider.select((state) => state.user));
    final isHost =
        user != null &&
        (lodging.host?.id == user.id || lodging.hostId == user.id);
    final price = lodging.pricePerNight == null
        ? 'Price on request'
        : '${detailMoney(lodging.pricePerNight, lodging.currency)} / night';
    final badges = <String>[
      if (lodging.host?.isSuperhost == true) 'Superhost',
      if (lodging.identityChecks?.identityVerified == true)
        'Verified listing manager',
      if (lodging.identityChecks?.physicallyInspected == true)
        'Physically inspected',
      if (lodging.identityChecks?.organizationVerified == true)
        'Verified organization',
      if (lodging.ownershipEvidenceReviewed) 'Ownership evidence reviewed',
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lodging details'),
        actions: [
          SavedListingButton(
            kind: 'lodgings',
            id: lodging.id,
            initialValue: lodging.isFavorited,
          ),
          if (isHost)
            PopupMenuButton<String>(
              tooltip: 'Manage lodging',
              onSelected: (value) => _manageLodging(value, lodging),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'availability',
                  child: Text(
                    lodging.isAvailable == true
                        ? 'Mark unavailable'
                        : 'Mark available',
                  ),
                ),
                const PopupMenuItem(
                  value: 'rooms',
                  child: Text('Manage rooms'),
                ),
                const PopupMenuItem(value: 'edit', child: Text('Edit lodging')),
                const PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete lodging'),
                ),
              ],
            ),
        ],
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: _fetchLodging,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.symmetric(
                    horizontal:
                        (MediaQuery.sizeOf(context).width - 800).clamp(
                          0,
                          double.infinity,
                        ) /
                        2,
                  ),
                  sliver: SliverMainAxisGroup(
                    slivers: [
                      SliverToBoxAdapter(
                        child: ListingDetailGallery(
                          heroTag: 'lodging_image_${lodging.id}',
                          images:
                              lodging.media
                                  ?.map(
                                    (image) => ImageHelper.fixUrl(image.url),
                                  )
                                  .toList() ??
                              [],
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_error != null)
                                MaterialBanner(
                                  content: const Text(
                                    'Showing saved details. Refresh to try again.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: _fetchLodging,
                                      child: const Text('Retry'),
                                    ),
                                  ],
                                ),
                              ListingDetailHeader(
                                title: lodging.title,
                                category:
                                    const {
                                      'hotel': 'Hotel',
                                      'lodge': 'Lodge',
                                      'guest_house': 'Guesthouse',
                                      'guesthouse': 'Guesthouse',
                                      'resort': 'Resort',
                                      'villa': 'Villa',
                                      'cabin': 'Cabin',
                                      'campsite': 'Campsite',
                                      'bnb': 'B&B',
                                    }[lodging.type] ??
                                    'Lodging',
                                location: [lodging.city, lodging.country]
                                    .whereType<String>()
                                    .where((value) => value.isNotEmpty)
                                    .join(', '),
                                price: price,
                                caption:
                                    'Listed nightly rate · Select a room for its price.',
                                badges: badges,
                              ),
                              const SizedBox(height: 16),
                              Wrap(
                                spacing: 16,
                                runSpacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    lodging.ratingsCount > 0
                                        ? '★ ${lodging.averageRating.toStringAsFixed(1)} · ${lodging.ratingsCount} ${lodging.ratingsCount == 1 ? 'review' : 'reviews'}'
                                        : 'Not yet reviewed',
                                  ),
                                  if (!isHost)
                                    TextButton.icon(
                                      onPressed: () =>
                                          _showRatingDialog(context, ref),
                                      icon: const Icon(
                                        Icons.rate_review_outlined,
                                      ),
                                      label: const Text('Write a review'),
                                    ),
                                ],
                              ),
                              ListingDetailSection(
                                title: 'At a glance',
                                child: ListingDetailFacts(
                                  facts: [
                                    if (lodging.maxGuests != null)
                                      (
                                        label: 'Capacity per room',
                                        value:
                                            'Up to ${lodging.maxGuests} guests',
                                      ),
                                    if (lodging.totalRooms != null)
                                      (
                                        label: 'Rooms at this property',
                                        value: '${lodging.totalRooms}',
                                      ),
                                    (
                                      label: 'Listing availability',
                                      value: lodging.isAvailable == false
                                          ? 'Currently unavailable'
                                          : 'Check your dates',
                                    ),
                                  ],
                                ),
                              ),
                              ListingDetailSection(
                                title: 'About this stay',
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      lodging.description?.trim().isNotEmpty ==
                                              true
                                          ? lodging.description!
                                          : 'No description provided yet.',
                                      maxLines: _isDescriptionExpanded
                                          ? null
                                          : 6,
                                      overflow: _isDescriptionExpanded
                                          ? null
                                          : TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyLarge
                                          ?.copyWith(height: 1.5),
                                    ),
                                    if ((lodging.description?.length ?? 0) >
                                        150)
                                      Align(
                                        alignment: Alignment.centerLeft,
                                        child: TextButton(
                                          onPressed: () => setState(
                                            () => _isDescriptionExpanded =
                                                !_isDescriptionExpanded,
                                          ),
                                          child: Text(
                                            _isDescriptionExpanded
                                                ? 'Show less'
                                                : 'Read more',
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                          child: LodgingInventoryPanel(
                            dates: _inventoryDates,
                            loading: _inventoryLoading,
                            availableRooms: _inventory?.availableRooms,
                            error: _inventoryError,
                            onChooseDates: _chooseInventoryDates,
                            onRefresh: _loadInventory,
                          ),
                        ),
                      ),
                      if (lodging.rooms?.isNotEmpty == true) ...[
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
                            child: Text(
                              'Choose your room',
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          sliver: SliverList.builder(
                            itemCount: lodging.rooms!.length,
                            itemBuilder: (_, index) {
                              final room = lodging.rooms![index];
                              return LodgingRoomCard(
                                key: ValueKey(room.id),
                                room: room,
                                availableRooms: _inventory?.rooms[room.id],
                                availabilityDates: _inventoryDates,
                                checkingAvailability: _inventoryLoading,
                                onOpen: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => RoomDetailScreen(
                                      room: room,
                                      lodging: lodging,
                                      initialDates: _inventoryDates,
                                      availableRooms:
                                          _inventory?.rooms[room.id],
                                      loadAvailability: (dates) => ref
                                          .read(lodgingRepositoryProvider)
                                          .fetchAvailability(
                                            lodging.id,
                                            dates.start,
                                            dates.end,
                                            roomId: room.id,
                                          ),
                                      availabilityLabel:
                                          _inventory?.rooms[room.id] == null
                                          ? null
                                          : '${_inventory!.rooms[room.id]} available · ${DateFormat.MMMd().format(_inventoryDates.start)} – ${DateFormat.MMMd().format(_inventoryDates.end)}. Availability is checked again when booking.',
                                      onReserveStay: isHost
                                          ? null
                                          : (dates, rooms) =>
                                                _showBookingDialog(
                                                  context,
                                                  lodging,
                                                  room: room,
                                                  initialDates: dates,
                                                  initialRooms: rooms,
                                                ),
                                    ),
                                  ),
                                ),
                                onReserve: isHost
                                    ? null
                                    : () => _showBookingDialog(
                                        context,
                                        lodging,
                                        room: room,
                                      ),
                              );
                            },
                          ),
                        ),
                      ],
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (lodging.amenities?.isNotEmpty == true)
                                ListingDetailSection(
                                  title: 'What this place offers',
                                  child: ListingFeatureList(
                                    features: lodging.amenities!,
                                  ),
                                ),
                              if (lodging.rules?.isNotEmpty == true)
                                ListingDetailSection(
                                  title: 'House rules',
                                  child: ListingFeatureList(
                                    features: lodging.rules!,
                                  ),
                                ),
                              if (validMapCoordinates(
                                lodging.latitude,
                                lodging.longitude,
                              ))
                                ListingDetailSection(
                                  title: "Where you'll stay",
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (lodging.address?.isNotEmpty == true)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            bottom: 12,
                                          ),
                                          child: Text(lodging.address!),
                                        ),
                                      _locationMap(lodging),
                                    ],
                                  ),
                                ),
                              if (lodging.host != null)
                                ListingDetailSection(
                                  title: 'Your host',
                                  child: ListingDetailFacts(
                                    facts: [
                                      (
                                        label: 'Hosted by',
                                        value: lodging.host!.name,
                                      ),
                                    ],
                                  ),
                                ),
                              ListingDetailSection(
                                title: 'Guest reviews',
                                child: LodgingReviewsSection(
                                  lodgingId: lodging.id,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_isLoading)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(
                semanticsLabel: 'Refreshing details',
              ),
            ),
        ],
      ),
      bottomNavigationBar: isHost
          ? null
          : LodgingReservationBar(
              price: price,
              available: lodging.isAvailable != false,
              onReserve: () => _showBookingDialog(context, lodging),
            ),
    );
  }
}

class _BookingCounter extends StatelessWidget {
  const _BookingCounter({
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
