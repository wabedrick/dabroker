import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/account_activity.dart';
import '../models/activity_route.dart';

export '../models/activity_route.dart';

/// Opens the screen a notification refers to. The server still checks access
/// on every screen; this only routes.
Future<void> openActivityTarget(
  BuildContext context,
  WidgetRef ref,
  AccountActivity activity,
) async {
  final target = activity.target;
  if (target == null) return;
  final location = activityTargetLocation(target, title: activity.title);
  if (location != null) await context.push(location);
}
