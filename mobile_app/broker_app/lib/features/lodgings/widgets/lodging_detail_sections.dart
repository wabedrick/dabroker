import 'package:broker_app/core/widgets/photo_placeholder.dart';
import 'package:broker_app/core/utils/image_helper.dart';
import '../models/lodging_detail_facts.dart';
import '../models/stay_price_estimate.dart';
import 'package:broker_app/core/widgets/listing_detail_widgets.dart';
import 'package:broker_app/data/models/lodging_room.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/safety/models/report_subject.dart';
import 'package:broker_app/features/safety/widgets/report_sheet.dart';
import 'package:broker_app/features/lodgings/providers/lodging_reviews_provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

class LodgingRoomCard extends StatelessWidget {
  const LodgingRoomCard({
    super.key,
    required this.room,
    required this.onOpen,
    this.onReserve,
    this.availableRooms,
    this.availabilityDates,
    this.checkingAvailability = false,
  });
  final LodgingRoom room;
  final VoidCallback onOpen;
  final VoidCallback? onReserve;
  final int? availableRooms;
  final DateTimeRange? availabilityDates;
  final bool checkingAvailability;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (room.media?.isNotEmpty == true)
            InkWell(
              onTap: onOpen,
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: LayoutBuilder(
                  builder: (context, constraints) => CachedNetworkImage(
                    imageUrl: ImageHelper.fixUrl(room.media!.first.url),
                    fit: BoxFit.cover,
                    memCacheWidth:
                        ((constraints.maxWidth *
                                        MediaQuery.devicePixelRatioOf(context) /
                                        128)
                                    .ceil() *
                                128)
                            .clamp(128, 1000),
                    fadeInDuration: photoFadeIn(context),
                    fadeInCurve: Curves.easeOut,
                    placeholder: (_, __) => const PhotoLoadingPlaceholder(),
                    errorWidget: (_, __, ___) =>
                        const PhotoUnavailable(label: 'Photo unavailable'),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(room.name, style: theme.textTheme.titleLarge),
                if (room.roomType?.isNotEmpty == true) Text(room.roomType!),
                if (availabilityDates != null) ...[
                  const SizedBox(height: 8),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      checkingAvailability
                          ? 'Checking availability…'
                          : availableRooms == null
                          ? 'Check availability for this room type'
                          : availableRooms == 0
                          ? 'Sold out for these dates'
                          : '$availableRooms ${availableRooms == 1 ? 'room' : 'rooms'} available for these dates',
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  room.price == null
                      ? 'Price on request'
                      : '${detailMoney(room.price, room.currency)} / room / night',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Text('Excluding taxes'),
                if (room.capacity != null) ...[
                  const SizedBox(height: 8),
                  Text('Sleeps up to ${room.capacity} guests'),
                ],
                if (room.description?.isNotEmpty == true) ...[
                  const SizedBox(height: 12),
                  Text(room.description!, style: theme.textTheme.bodyLarge),
                ],
                if (room.features?.isNotEmpty == true) ...[
                  const SizedBox(height: 8),
                  ListingFeatureList(features: room.features!),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: onOpen,
                      child: const Text('Room details'),
                    ),
                    if (onReserve != null)
                      FilledButton(
                        onPressed: room.isAvailable == false ? null : onReserve,
                        child: Text(
                          room.isAvailable == false
                              ? 'Unavailable'
                              : availableRooms == 0
                              ? 'Check other dates'
                              : 'Book this room',
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class LodgingReviewsSection extends ConsumerWidget {
  const LodgingReviewsSection({super.key, required this.lodgingId});
  final String lodgingId;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(lodgingReviewsProvider(lodgingId))
      .when(
        loading: () => const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (_, __) => TextButton.icon(
          onPressed: () => ref.invalidate(lodgingReviewsProvider(lodgingId)),
          icon: const Icon(Icons.refresh),
          label: const Text('Could not load reviews. Retry'),
        ),
        data: (reviews) {
          if (reviews.isEmpty) {
            return const Text(
              'No reviews yet. Share your experience after your stay.',
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: reviews
                .map(
                  (review) => Card(
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  review.user?.name ?? 'Guest',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                              ),
                              if (review.id != null &&
                                  (review.user == null ||
                                      review.user!.id !=
                                          ref
                                              .watch(authStateProvider)
                                              .user
                                              ?.id))
                                IconButton(
                                  tooltip: 'Report this review',
                                  icon: const Icon(Icons.flag_outlined),
                                  onPressed: () => reportContent(
                                    context,
                                    ref,
                                    ReportSubject.review(review.id!),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 12,
                            runSpacing: 6,
                            children: [
                              Text('★ ${review.rating} / 5'),
                              if (review.createdAt != null)
                                Text(
                                  DateFormat.yMMMd().format(review.createdAt!),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            review.review?.trim().isNotEmpty == true
                                ? review.review!
                                : 'No written review.',
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ],
                      ),
                    ),
                  ),
                )
                .toList(),
          );
        },
      );
}

/// This is an estimate from the displayed rate; Laravel determines the booking total.
class LodgingBookingEstimate extends StatelessWidget {
  const LodgingBookingEstimate({
    super.key,
    required this.rate,
    required this.currency,
    required this.nights,
    required this.rooms,
  });
  final num rate;
  final String? currency;
  final int nights, rooms;
  @override
  Widget build(BuildContext context) => ListingDetailSection(
    title: 'Stay estimate',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListingDetailFacts(
          facts: [
            (
              label: 'Rate per room / night',
              value: detailMoney(rate, currency),
            ),
            (
              label: 'Your stay',
              value:
                  '$nights ${nights == 1 ? 'night' : 'nights'} · $rooms ${rooms == 1 ? 'room' : 'rooms'}',
            ),
            (
              label: 'Room subtotal · excluding taxes',
              value:
                  StayPriceEstimate(
                    rate: rate,
                    nights: nights,
                    rooms: rooms,
                  ).fitsBookingLimit
                  ? detailMoney(
                      StayPriceEstimate(
                        rate: rate,
                        nights: nights,
                        rooms: rooms,
                      ).subtotal,
                      currency,
                    )
                  : 'Contact the host for this stay',
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          '${detailMoney(rate, currency)} × $nights ${nights == 1 ? 'night' : 'nights'} × $rooms ${rooms == 1 ? 'room' : 'rooms'}',
        ),
        const SizedBox(height: 8),
        const Text(
          'Taxes are not included. Confirm any applicable taxes with the host before paying.',
        ),
        const Text(
          'Based on the displayed room rate. The server confirms the price and availability when you submit your booking request.',
        ),
        const SizedBox(height: 16),
      ],
    ),
  );
}
