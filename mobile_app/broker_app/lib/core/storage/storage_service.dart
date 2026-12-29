import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:convert';

import 'offline_vault.dart';

class StorageService {
  final SharedPreferences _prefs;
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();

  late final Future<void> _tokenMigration;

  StorageService(this._prefs) {
    _tokenMigration = _migrateLegacyToken();
  }

  Future<void> _migrateLegacyToken() async {
    final legacyToken = _prefs.getString('auth_token');
    if (legacyToken == null) return;
    try {
      final current = await _secureStorage.read(key: 'auth_token');
      if ((current == null || current.isEmpty) && legacyToken.isNotEmpty) {
        await _secureStorage.write(key: 'auth_token', value: legacyToken);
      }
      await _prefs.remove('auth_token');
    } catch (_) {
      // Keep the old token available for migration on the next launch.
    }
  }

  Future<void> saveAuthToken(String token) async {
    await _tokenMigration;
    await _secureStorage.write(key: 'auth_token', value: token);
    await _prefs.remove('auth_token');
  }

  Future<String?> getAuthToken() async {
    try {
      await _tokenMigration.timeout(const Duration(seconds: 3));
      return await _secureStorage
          .read(key: 'auth_token')
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      return null;
    }
  }

  Future<void> clearAuthToken() async {
    await _tokenMigration;
    await _prefs.remove('auth_token');
    await _secureStorage.delete(key: 'auth_token');
  }

  /// Lets an administrator skip the emailed code here. Kept after signing out;
  /// the server ends it after 7 days or when the account's password changes.
  Future<void> saveTrustedDeviceToken(String token) =>
      _secureStorage.write(key: 'trusted_device_token', value: token);

  Future<String?> getTrustedDeviceToken() async {
    try {
      return await _secureStorage
          .read(key: 'trusted_device_token')
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      return null; // Signing in then asks for a code.
    }
  }

  /// Forgets everything about the person who used this phone. For an account
  /// that no longer exists; signing out keeps the preferences.
  Future<void> eraseEverything() async {
    await clearAuthToken();
    await clearUser();
    await _secureStorage.delete(key: 'trusted_device_token');
    await _prefs.clear();
  }

  Future<bool> get isLoggedIn async =>
      (await getAuthToken())?.isNotEmpty ?? false;

  // User Data
  Future<void> saveUser(Map<String, dynamic> user) async {
    await _prefs.setString('user', jsonEncode(user));
  }

  Map<String, dynamic>? getUser() {
    final userJson = _prefs.getString('user');
    if (userJson != null) {
      return jsonDecode(userJson) as Map<String, dynamic>;
    }
    return null;
  }

  /// Also removes the private records saved for offline use.
  Future<void> clearUser() async {
    await _prefs.remove('user');
    await const OfflineVault().clear();
  }

  // Generic Methods
  Future<void> saveString(String key, String value) async {
    await _prefs.setString(key, value);
  }

  String? getString(String key) {
    return _prefs.getString(key);
  }

  Future<void> saveBool(String key, bool value) async {
    await _prefs.setBool(key, value);
  }

  bool? getBool(String key) {
    return _prefs.getBool(key);
  }

  Future<void> saveInt(String key, int value) async {
    await _prefs.setInt(key, value);
  }

  int? getInt(String key) {
    return _prefs.getInt(key);
  }

  Future<void> remove(String key) async {
    await _prefs.remove(key);
  }

  Future<void> clear() async {
    await _prefs.clear();
  }
}
