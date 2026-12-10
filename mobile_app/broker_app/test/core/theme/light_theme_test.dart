import 'package:broker_app/core/theme/theme_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'light appearance ignores dark system and old saved dark preference',
    (tester) async {
      SharedPreferences.setMockInitialValues({'theme_mode': 'dark'});
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      Brightness? brightness;
      await tester.pumpWidget(
        ProviderScope(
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
      expect(brightness, Brightness.light);
    },
  );
}
