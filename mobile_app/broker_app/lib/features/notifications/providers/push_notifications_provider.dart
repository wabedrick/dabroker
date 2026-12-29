import 'dart:async';

import 'package:broker_app/core/notifications/firebase_push_messaging.dart';
import 'package:broker_app/core/notifications/notification_service.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/activity_route.dart';
import '../services/notification_background_handler.dart';
import 'activity_providers.dart';
import 'notification_counters_provider.dart';

/// Routes that tapped push notifications ask to open. The app widget, which
/// owns the router, listens and navigates.
final pushOpenRequestsProvider = Provider<StreamController<String>>((ref) {
  final requests = StreamController<String>.broadcast();
  ref.onDispose(requests.close);
  return requests;
});

final notificationServiceProvider = Provider<NotificationService>((ref) {
  final repository = ref.watch(notificationRepositoryProvider);
  final service = NotificationService(
    client: FirebasePushMessagingClient(
      backgroundHandler: firebaseMessagingBackgroundHandler,
    ),
    onRefresh: () async {
      await Future.wait([
        ref.read(notificationCountersProvider.notifier).refresh(),
        if (ref.exists(activityProvider))
          ref.read(activityProvider.notifier).load(),
      ]);
    },
    onToken: (token) async {
      if (ref.read(authStateProvider).isAuthenticated) {
        await repository.registerDeviceToken(token);
      }
    },
    onOpen: (target) {
      final location = activityTargetLocation(target);
      final requests = ref.read(pushOpenRequestsProvider);
      if (location != null && !requests.isClosed) requests.add(location);
    },
    isSignedIn: () => ref.read(authStateProvider).isAuthenticated,
    onUnavailable: () => debugPrint('Push notifications are unavailable.'),
  );
  ref.listen(
    authStateProvider.select(
      (state) => state.isAuthenticated ? state.user?.id : null,
    ),
    (previous, next) {
      if (next != null && next != previous) {
        unawaited(service.registerDeviceToken());
      }
    },
  );
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});
