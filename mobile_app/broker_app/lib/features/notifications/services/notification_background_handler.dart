import 'package:broker_app/core/config/app_config.dart';
import 'package:broker_app/core/notifications/firebase_push_messaging.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/notification_counters_provider.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  await FirebaseBootstrapper.ensureInitialized();
  if (!FirebaseBootstrapper.available) return;
  await AppConfig.load();
  final (prefs, directory) = await (
    SharedPreferences.getInstance(),
    getApplicationDocumentsDirectory(),
  ).wait;
  await refreshNotificationCountersInContainer(
    ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        cacheDirectoryProvider.overrideWithValue(directory.path),
      ],
    ),
  );
}

/// No UI notifier is created in a background isolate. Its repository request
/// must finish before the container and its dependencies are released.
Future<void> refreshNotificationCountersInContainer(
  ProviderContainer container,
) async {
  try {
    await container.read(notificationRepositoryProvider).fetchCounters();
  } finally {
    container.dispose();
  }
}
