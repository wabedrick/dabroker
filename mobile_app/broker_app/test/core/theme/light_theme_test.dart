import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/theme/theme_mode_tile.dart';
import 'package:broker_app/core/theme/theme_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'a dark or system choice from an older version restarts on light',
    () async {
      for (final old in ['dark', 'system']) {
        SharedPreferences.setMockInitialValues({'theme_mode': old});
        final prefs = await SharedPreferences.getInstance();
        expect(ThemeModeNotifier(prefs).state, ThemeMode.light);
      }
    },
  );

  test(
    'new installs default to light and saved dark choice survives a new container',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);
      expect(container.read(themeModeProvider), ThemeMode.light);
      await container
          .read(themeModeProvider.notifier)
          .setThemeMode(ThemeMode.dark);
      expect(prefs.getString(themeModeKey), 'dark');
      final restored = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(restored.dispose);
      expect(restored.read(themeModeProvider), ThemeMode.dark);
      await restored
          .read(themeModeProvider.notifier)
          .setThemeMode(ThemeMode.light);
      expect(prefs.getString(themeModeKey), 'light');
    },
  );

  testWidgets(
    'appearance control switches live brightness and saves the choice',
    (tester) async {
      SharedPreferences.setMockInitialValues({themeModeKey: 'light'});
      final prefs = await SharedPreferences.getInstance();
      Brightness? brightness;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: Consumer(
            builder: (context, ref, _) => MaterialApp(
              theme: ThemeData.light(),
              darkTheme: ThemeData.dark(),
              themeMode: ref.watch(themeModeProvider),
              home: Builder(
                builder: (context) {
                  brightness = Theme.of(context).brightness;
                  return const Scaffold(body: ThemeModeTile());
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(brightness, Brightness.light);
      await tester.tap(find.text('Appearance'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(brightness, Brightness.dark);
      expect(prefs.getString(themeModeKey), 'dark');
      await tester.tap(find.text('Appearance'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();
      expect(brightness, Brightness.light);
      expect(prefs.getString(themeModeKey), 'light');
    },
  );

  testWidgets('system preference follows device brightness', (tester) async {
    SharedPreferences.setMockInitialValues({themeModeKey: 'system'});
    final prefs = await SharedPreferences.getInstance();
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    Brightness? brightness;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: Consumer(
          builder: (context, ref, _) => MaterialApp(
            theme: ThemeData.light(),
            darkTheme: ThemeData.dark(),
            themeMode: ref.watch(themeModeProvider),
            home: Builder(
              builder: (context) {
                brightness = Theme.of(context).brightness;
                return const Scaffold(body: Text('DaBroker'));
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(brightness, Brightness.dark);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(brightness, Brightness.light);
  });
}
