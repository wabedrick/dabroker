import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/app_providers.dart';

final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>(
  (ref) => ThemeModeNotifier(ref.watch(sharedPreferencesProvider)),
);

/// Everyone starts on Light. Choices saved under the older 'theme_mode' name are
/// ignored: they left many phones following a dark device.
const themeModeKey = 'appearance_mode';

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier(this._preferences)
    : super(switch (_preferences.getString(themeModeKey)) {
        'dark' => ThemeMode.dark,
        'system' => ThemeMode.system,
        _ => ThemeMode.light,
      });

  final SharedPreferences _preferences;

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    await _preferences.setString(themeModeKey, mode.name);
  }
}
