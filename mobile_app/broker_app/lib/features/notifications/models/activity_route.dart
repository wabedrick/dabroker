import 'package:broker_app/app/routes.dart';

import 'account_activity.dart';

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
  'report',
}.contains(target.kind);

/// The route a notification target opens, or null if this version can't
/// open it. Shared by the inbox and tapped push notifications.
String? activityTargetLocation(ActivityTarget target, {String? title}) {
  if (!canOpenActivityTarget(target)) return null;
  // Every destination is a route, shared with links.
  return switch (target.kind) {
    'booking' => AppRoutes.booking(target.id),
    'inquiry' => AppRoutes.chat(target.id, title: title),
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
    'report' => AppRoutes.adminReports(report: target.id),
    _ => null,
  };
}
