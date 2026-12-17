import 'package:broker_app/app/routes.dart';
import 'package:go_router/go_router.dart';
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
  // Every destination is a route, shared with links.
  final location = switch (target.kind) {
    'booking' => AppRoutes.booking(target.id),
    'inquiry' => AppRoutes.chat(target.id, title: activity.title),
    'property' => AppRoutes.property(target.id),
    'lodging' => AppRoutes.lodging(target.id),
    'auction' => AppRoutes.auction(target.id),
    'verification' => AppRoutes.verification(),
    'payment' => AppRoutes.billing,
    'subscription' => AppRoutes.subscriptions(),
    'organization' => AppRoutes.organizations,
    'verification_review' => AppRoutes.adminReview(),
    'property_review' => AppRoutes.adminReview(propertyId: target.id),
    'lodging_review' => AppRoutes.adminReview(lodgingId: target.id),
    'deletion_review' => AppRoutes.adminDeletions,
    _ => null,
  };
  if (location != null) await context.push(location);
}
