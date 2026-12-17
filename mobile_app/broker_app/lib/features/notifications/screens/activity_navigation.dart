import 'package:broker_app/app/routes.dart';
import 'package:go_router/go_router.dart';
import 'package:broker_app/features/admin/screens/admin_review_screen.dart';
import 'package:broker_app/features/marketplace/screens/billing_history_screen.dart';
import 'package:broker_app/features/marketplace/screens/marketplace_verification_screen.dart';
import 'package:broker_app/features/marketplace/screens/organizations_screen.dart';
import 'package:broker_app/features/marketplace/screens/subscriptions_screen.dart';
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
  // Destinations with routes open by path (shared with links).
  final location = switch (target.kind) {
    'booking' => AppRoutes.booking(target.id),
    'inquiry' => AppRoutes.chat(target.id, title: activity.title),
    'property' => AppRoutes.property(target.id),
    'lodging' => AppRoutes.lodging(target.id),
    'auction' => AppRoutes.auction(target.id),
    _ => null,
  };
  if (location != null) {
    await context.push(location);
    return;
  }
  Widget? screen;
  switch (target.kind) {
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
