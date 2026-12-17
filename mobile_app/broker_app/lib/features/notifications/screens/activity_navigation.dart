import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/features/admin/screens/admin_review_screen.dart';
import 'package:broker_app/features/auctions/screens/auction_detail_screen.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/bookings/providers/booking_provider.dart';
import 'package:broker_app/features/bookings/screens/booking_detail_screen.dart';
import 'package:broker_app/features/inquiries/screens/chat_screen.dart';
import 'package:broker_app/features/lodgings/screens/lodging_detail_screen.dart';
import 'package:broker_app/features/marketplace/screens/billing_history_screen.dart';
import 'package:broker_app/features/marketplace/screens/marketplace_verification_screen.dart';
import 'package:broker_app/features/marketplace/screens/organizations_screen.dart';
import 'package:broker_app/features/marketplace/screens/subscriptions_screen.dart';
import 'package:broker_app/features/properties/screens/property_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/account_activity.dart';

/// Whether this app version can open [target]. Unknown kinds stay readable
/// in the list but are not tappable.
bool canOpenActivityTarget(ActivityTarget target) => const {
  'booking',
  'inquiry',
  'property',
  'lodging',
  'auction',
  'verification',
  'payment',
  'subscription',
  'organization',
  'verification_review',
  'property_review',
  'lodging_review',
  'deletion_review',
}.contains(target.kind);

/// Opens the screen a notification refers to. The server still checks access
/// on every screen; this only routes.
Future<void> openActivityTarget(
  BuildContext context,
  WidgetRef ref,
  AccountActivity activity,
) async {
  final target = activity.target;
  if (target == null || !canOpenActivityTarget(target)) return;
  Widget? screen;
  switch (target.kind) {
    case 'booking':
      try {
        final booking = await ref
            .read(bookingRepositoryProvider)
            .getBooking(target.id);
        if (!context.mounted) return;
        final userId = ref.read(authStateProvider).user?.id;
        screen = BookingDetailScreen(
          booking: booking,
          isHost: booking.userId != userId,
        );
      } catch (error) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showAppSnackBar(
          AppSnackBar.error(
            content: Text(ApiErrorHandler.getErrorMessage(error)),
          ),
        );
        return;
      }
    case 'inquiry':
      screen = ChatScreen(inquiryId: target.id, title: activity.title);
    case 'property':
      screen = PropertyDetailScreen(propertyId: target.id);
    case 'lodging':
      screen = LodgingDetailScreen(lodgingId: target.id);
    case 'auction':
      screen = AuctionDetailScreen(auctionPublicId: target.id);
    case 'verification':
      screen = const MarketplaceVerificationScreen();
    case 'payment':
      screen = const BillingHistoryScreen();
    case 'subscription':
      screen = const SubscriptionsScreen();
    case 'organization':
      screen = const OrganizationsScreen();
    case 'verification_review':
      screen = const AdminReviewScreen();
    case 'property_review':
      screen = AdminReviewScreen(propertyId: target.id);
    case 'lodging_review':
      screen = AdminReviewScreen(lodgingId: target.id);
    case 'deletion_review':
      screen = const AdminReviewScreen(deletions: true);
  }
  final destination = screen;
  if (destination == null || !context.mounted) return;
  await Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => destination));
}
