import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Encrypted copies of private records, kept for use without a connection.
///
/// Everything here belongs to the current session: nothing is written while
/// signed out, and `StorageService.clearUser` empties it. Problems with the
/// phone's storage are never reported, because online use must not depend on it.
class OfflineVault {
  const OfflineVault([this._storage = const FlutterSecureStorage()]);

  static const authTokenKey = 'auth_token';
  static const bookingsKey = 'offline_bookings';
  static const _limit = Duration(seconds: 3);

  /// Shared by every instance, so a save that is already running finishes
  /// before sign-out clears the vault, and none can follow it.
  static Future<void>? _running;

  final FlutterSecureStorage _storage;

  Future<String?> read(String key) => _run(() => _get(key));

  /// Replaces the value with the result of [change].
  Future<void> update(String key, String Function(String? current) change) =>
      _run(() async {
        if ((await _get(authTokenKey) ?? '').isEmpty) return;
        final value = change(await _get(key));
        await _storage.write(key: key, value: value).timeout(_limit);
      });

  Future<void> clear() =>
      _run(() => _storage.delete(key: bookingsKey).timeout(_limit));

  Future<String?> _get(String key) => _storage.read(key: key).timeout(_limit);

  Future<T?> _run<T>(Future<T?> Function() action) {
    final previous = _running;
    late final Future<T?> result;
    result = () async {
      await previous;
      try {
        return await action();
      } catch (_) {
        return null;
      } finally {
        if (identical(_running, result)) _running = null;
      }
    }();
    return _running = result;
  }
}
