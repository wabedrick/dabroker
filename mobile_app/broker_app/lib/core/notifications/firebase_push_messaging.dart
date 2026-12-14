import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'notification_service.dart';

class FirebaseBootstrapper {
  static bool _available = true;
  static bool get available => _available;

  static Future<void> ensureInitialized() async {
    if (!_available) return;
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
    } catch (_) {
      _available = false;
      debugPrint('Firebase initialization is unavailable.');
    }
  }
}

class FirebasePushMessagingClient implements PushMessagingClient {
  FirebasePushMessagingClient({required this.backgroundHandler});
  final BackgroundMessageHandler backgroundHandler;

  @override
  Future<bool> initialize() async {
    await FirebaseBootstrapper.ensureInitialized();
    if (!FirebaseBootstrapper.available) return false;
    FirebaseMessaging.onBackgroundMessage(backgroundHandler);
    await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );
    return true;
  }

  @override
  Stream<bool> get foregroundRefreshes => FirebaseMessaging.onMessage.map(
    (message) => message.data['refreshCounters'] != 'false',
  );
  @override
  Stream<bool> get openedRefreshes => FirebaseMessaging.onMessageOpenedApp.map(
    (message) => message.data['refreshCounters'] != 'false',
  );
  @override
  Stream<String> get tokenChanges => FirebaseMessaging.instance.onTokenRefresh;
  @override
  Future<bool> shouldRefreshInitially() async {
    final message = await FirebaseMessaging.instance.getInitialMessage();
    return message != null && message.data['refreshCounters'] != 'false';
  }

  @override
  Future<String?> token() => FirebaseMessaging.instance.getToken();
}
