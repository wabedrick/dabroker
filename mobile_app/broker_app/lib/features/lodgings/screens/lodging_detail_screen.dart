import 'dart:async';

import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/maps/listing_location_map.dart';
import 'package:broker_app/core/maps/map_support.dart';
import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/core/utils/image_helper.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/widgets/listing_detail_gallery.dart';
import 'package:broker_app/core/widgets/listing_detail_scaffold.dart';
import 'package:broker_app/core/widgets/listing_detail_widgets.dart';
import 'package:broker_app/core/widgets/rating_dialog.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/lodging_room.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/lodgings/models/lodging_detail_facts.dart';
import 'package:broker_app/features/lodgings/providers/lodging_detail_controller.dart';
import 'package:broker_app/features/lodgings/providers/lodging_list_provider.dart';
import 'package:broker_app/features/lodgings/screens/room_detail_screen.dart';
import 'package:broker_app/features/lodgings/widgets/lodging_booking_sheet.dart';
import 'package:broker_app/features/lodgings/widgets/lodging_detail_sections.dart';
import 'package:broker_app/features/lodgings/widgets/lodging_inventory_panel.dart';
import 'package:broker_app/features/lodgings/widgets/lodging_reservation_bar.dart';
import 'package:broker_app/features/safety/models/report_subject.dart';
import 'package:broker_app/features/safety/widgets/report_sheet.dart';
import 'package:broker_app/features/saved_listings/widgets/saved_listing_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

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
  bool _bookingOpen = false;
  Timer? _inventoryTimer;

  LodgingDetailKey get _key =>
      (id: widget.lodgingId, initial: widget.initialLodging);

  LodgingDetailController get _controller =>
      ref.read(lodgingDetailProvider(_key).notifier);

  LodgingDetailState get _state => ref.read(lodgingDetailProvider(_key));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startInventoryTimer();
  }

  /// Room availability changes as other guests book, so it is refreshed
  /// every 30 seconds while this page is on top and the app is open.
  void _startInventoryTimer() {
    _inventoryTimer?.cancel();
    _inventoryTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted &&
          ModalRoute.of(context)?.isCurrent == true &&
          !_state.inventoryLoading &&
          _state.lodging != null) {
        _controller.loadInventory();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startInventoryTimer();
      if (_state.lodging != null) _controller.loadInventory();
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

  void _showSnack(SnackBar snack) {
    if (mounted) ScaffoldMessenger.of(context).showAppSnackBar(snack);
  }

  Future<void> _chooseInventoryDates() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDateRangePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      initialDateRange: _state.dates,
    );
    if (!mounted || picked == null || !picked.end.isAfter(picked.start)) return;
    await _controller.loadInventory(picked);
  }

  void _showRatingDialog() {
    if (_state.lodging == null) return;
    showDialog(
      context: context,
      builder: (context) => RatingDialog(
        onSubmit: (rating, review) async {
          try {
            await _controller.rate(rating.toInt(), review);
            _showSnack(
              AppSnackBar.success(content: const Text('Rating submitted.')),
            );
          } catch (error) {
            _showSnack(
              AppSnackBar.error(
                content: Text(ApiErrorHandler.getErrorMessage(error)),
              ),
            );
          }
        },
      ),
    );
  }

  Future<void> _setAvailability(bool available) async {
    try {
      await _controller.setAvailability(available);
      _showSnack(
        AppSnackBar.success(
          content: Text(
            available
                ? 'Lodging is now available'
                : 'Lodging is now unavailable',
          ),
        ),
      );
    } catch (error) {
      _showSnack(
        AppSnackBar.error(
          content: Text(ApiErrorHandler.getErrorMessage(error)),
        ),
      );
    }
  }

  Future<void> _confirmDelete(String lodgingId) async {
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
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final navigator = Navigator.of(context);
    try {
      await ref.read(lodgingListProvider.notifier).deleteLodging(lodgingId);
      if (!mounted) return;
      navigator.pop(); // Return to the list.
      _showSnack(AppSnackBar.success(content: const Text('Lodging deleted.')));
    } catch (error) {
      _showSnack(
        AppSnackBar.error(
          content: Text(ApiErrorHandler.getErrorMessage(error)),
        ),
      );
    }
  }

  Future<void> _book(
    Lodging lodging, {
    LodgingRoom? room,
    DateTimeRange? dates,
    int rooms = 1,
  }) async {
    if (_bookingOpen || !mounted) return;
    if (ref.read(authStateProvider).user == null) {
      _showSnack(
        AppSnackBar.info(content: const Text('Sign in to request a booking.')),
      );
      return;
    }
    _bookingOpen = true;
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => LodgingBookingSheet(
          lodging: lodging,
          room: room,
          dates: dates ?? _state.dates,
          rooms: rooms,
          checkAvailability: _controller.loadInventory,
        ),
      );
    } finally {
      _bookingOpen = false;
      if (mounted) unawaited(_controller.loadInventory());
    }
  }

  Future<void> _manageLodging(String action, Lodging lodging) async {
    switch (action) {
      case 'availability':
        await _setAvailability(!(lodging.isAvailable ?? true));
      case 'rooms':
        await context.push(AppRoutes.lodgingRooms(lodging.id), extra: lodging);
        if (mounted) await _controller.load();
      case 'edit':
        await context.push(AppRoutes.editLodging(lodging.id), extra: lodging);
        if (mounted) await _controller.load();
      case 'delete':
        await _confirmDelete(lodging.id);
    }
  }

  Future<void> _guestAction(String action, Lodging lodging) async {
    switch (action) {
      case 'report':
        await reportContent(context, ref, ReportSubject.lodging(lodging.id));
      case 'report_host':
        await reportContent(
          context,
          ref,
          ReportSubject.person(lodging.host!.id),
        );
      case 'block_host':
        final blocked = await blockPerson(
          context,
          ref,
          userId: lodging.host!.id,
          name: lodging.host!.name,
        );
        if (!blocked || !mounted) return;
        ref.invalidate(lodgingListProvider);
        Navigator.of(context).pop(); // The lodging is no longer available.
    }
  }

  void _openRoom(Lodging lodging, LodgingRoom room, bool isHost) {
    final state = _state;
    final available = state.inventory?.rooms[room.id];
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RoomDetailScreen(
          room: room,
          lodging: lodging,
          initialDates: state.dates,
          availableRooms: available,
          loadAvailability: (dates) =>
              _controller.roomAvailability(room.id, dates),
          availabilityLabel: available == null
              ? null
              : '$available available · ${DateFormat.MMMd().format(state.dates.start)} – ${DateFormat.MMMd().format(state.dates.end)}. Availability is checked again when booking.',
          onReserveStay: isHost
              ? null
              : (dates, rooms) =>
                    _book(lodging, room: room, dates: dates, rooms: rooms),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(lodgingDetailProvider(_key));
    final lodging = state.lodging;
    if (lodging == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Lodging details')),
        body: state.loading
            ? const Center(child: CircularProgressIndicator())
            : _LoadFailure(onRetry: _controller.load),
      );
    }

    final userId = ref.watch(authStateProvider.select((s) => s.user?.id));
    final isHost = LodgingDetailFacts.hostedBy(lodging, userId);
    final facts = LodgingDetailFacts(lodging, isHost: isHost);

    final photos = [
      for (final image in lodging.media ?? const <LodgingMedia>[])
        (id: image.id, url: ImageHelper.fixUrl(image.url)),
    ].where((photo) => photo.url.isNotEmpty).toList();
    final images = [for (final photo in photos) photo.url];

    return ListingDetailScaffold(
      title: lodging.title,
      hasPhotos: images.isNotEmpty,
      loading: state.loading,
      onRefresh: _controller.load,
      actions: [
        SavedListingButton(
          kind: 'lodgings',
          id: lodging.id,
          initialValue: lodging.isFavorited,
        ),
        ListingBarButton(
          child: isHost
              ? _HostMenu(
                  lodging: lodging,
                  onSelected: (action) => _manageLodging(action, lodging),
                )
              : _GuestMenu(
                  host: lodging.host,
                  onSelected: (action) => _guestAction(action, lodging),
                ),
        ),
      ],
      body: (photoHeight) => CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: ListingDetailGallery(
              heroTag: 'lodging_image_${lodging.id}',
              height: photoHeight,
              images: images,
              onReport: isHost
                  ? null
                  : (context, index) => reportContent(
                      context,
                      ref,
                      photos[index].id == null
                          ? ReportSubject.lodging(lodging.id)
                          : ReportSubject.photo(photos[index].id!),
                    ),
            ),
          ),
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
                  child: _LodgingSummary(
                    facts: facts,
                    showStaleBanner: state.error != null,
                    onRetry: _controller.load,
                    onReview: _showRatingDialog,
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                    child: LodgingInventoryPanel(
                      dates: state.dates,
                      loading: state.inventoryLoading,
                      availableRooms: state.inventory?.availableRooms,
                      error: state.inventoryError,
                      onChooseDates: _chooseInventoryDates,
                      onRefresh: _controller.loadInventory,
                    ),
                  ),
                ),
                if (lodging.rooms?.isNotEmpty == true) ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              'Choose your room',
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text('Prices can differ by room.'),
                        ],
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
                          availableRooms: state.inventory?.rooms[room.id],
                          availabilityDates: state.dates,
                          checkingAvailability: state.inventoryLoading,
                          onOpen: () => _openRoom(lodging, room, isHost),
                          onReserve: isHost
                              ? null
                              : () => _book(lodging, room: room),
                        );
                      },
                    ),
                  ),
                ],
                SliverToBoxAdapter(child: _LodgingAbout(lodging)),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: isHost
          ? null
          : LodgingReservationBar(
              price: facts.price,
              available: lodging.isAvailable != false,
              onReserve: () => _book(lodging),
            ),
    );
  }
}

class _LoadFailure extends StatelessWidget {
  const _LoadFailure({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_outlined, size: 40),
          const SizedBox(height: 12),
          const Text('Could not load this lodging. Please try again.'),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    ),
  );
}

class _HostMenu extends StatelessWidget {
  const _HostMenu({required this.lodging, required this.onSelected});

  final Lodging lodging;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: 'Manage lodging',
    onSelected: onSelected,
    itemBuilder: (_) => [
      PopupMenuItem(
        value: 'availability',
        child: Text(
          lodging.isAvailable == true ? 'Mark unavailable' : 'Mark available',
        ),
      ),
      const PopupMenuItem(value: 'rooms', child: Text('Manage rooms')),
      const PopupMenuItem(value: 'edit', child: Text('Edit lodging')),
      const PopupMenuItem(value: 'delete', child: Text('Delete lodging')),
    ],
  );
}

/// Report and block options for guests.
class _GuestMenu extends StatelessWidget {
  const _GuestMenu({required this.host, required this.onSelected});

  final LodgingHost? host;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: 'Lodging options',
    onSelected: onSelected,
    itemBuilder: (_) => [
      const PopupMenuItem(value: 'report', child: Text('Report lodging')),
      if (host case final host?) ...[
        PopupMenuItem(value: 'report_host', child: Text('Report ${host.name}')),
        PopupMenuItem(value: 'block_host', child: Text('Block ${host.name}')),
      ],
    ],
  );
}

/// Title, price, badges, rating, key facts and the description.
class _LodgingSummary extends StatefulWidget {
  const _LodgingSummary({
    required this.facts,
    required this.showStaleBanner,
    required this.onRetry,
    required this.onReview,
  });

  final LodgingDetailFacts facts;
  final bool showStaleBanner;
  final VoidCallback onRetry;
  final VoidCallback onReview;

  @override
  State<_LodgingSummary> createState() => _LodgingSummaryState();
}

class _LodgingSummaryState extends State<_LodgingSummary> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final facts = widget.facts;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showStaleBanner)
            MaterialBanner(
              content: const Text(
                'Showing saved details. Refresh to try again.',
              ),
              actions: [
                TextButton(
                  onPressed: widget.onRetry,
                  child: const Text('Retry'),
                ),
              ],
            ),
          ListingDetailHeader(
            title: facts.lodging.title,
            category: facts.category,
            location: facts.location,
            // Guests see it in the reservation bar, which hosts do not have.
            price: facts.isHost ? facts.price : null,
            caption: facts.isHost
                ? 'Listed nightly rate · Rooms can have their own price.'
                : null,
            badges: facts.badges,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(facts.rating),
              if (!facts.isHost)
                TextButton.icon(
                  onPressed: widget.onReview,
                  icon: const Icon(Icons.rate_review_outlined),
                  label: const Text('Write a review'),
                ),
            ],
          ),
          ListingDetailSection(
            title: 'At a glance',
            child: ListingDetailFacts(facts: facts.glance),
          ),
          ListingDetailSection(
            title: 'About this stay',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  facts.description,
                  maxLines: _expanded ? null : 6,
                  overflow: _expanded ? null : TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyLarge?.copyWith(height: 1.5),
                ),
                if (facts.descriptionCollapses)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => setState(() => _expanded = !_expanded),
                      child: Text(_expanded ? 'Show less' : 'Read more'),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Amenities, rules, map, host and reviews.
class _LodgingAbout extends StatelessWidget {
  const _LodgingAbout(this.lodging);

  final Lodging lodging;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (lodging.amenities?.isNotEmpty == true)
            ListingDetailSection(
              title: 'What this place offers',
              child: ListingFeatureList(features: lodging.amenities!),
            ),
          if (lodging.rules?.isNotEmpty == true)
            ListingDetailSection(
              title: 'House rules',
              child: ListingFeatureList(features: lodging.rules!),
            ),
          if (validMapCoordinates(lodging.latitude, lodging.longitude))
            ListingDetailSection(
              title: "Where you'll stay",
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (lodging.address?.isNotEmpty == true)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(lodging.address!),
                    ),
                  ListingLocationMap(
                    latitude: lodging.latitude,
                    longitude: lodging.longitude,
                    title: lodging.title,
                  ),
                ],
              ),
            ),
          if (lodging.host != null)
            ListingDetailSection(
              title: 'Your host',
              child: ListingDetailFacts(
                facts: [(label: 'Hosted by', value: lodging.host!.name)],
              ),
            ),
          ListingDetailSection(
            title: 'Guest reviews',
            child: LodgingReviewsSection(lodgingId: lodging.id),
          ),
        ],
      ),
    );
  }
}
