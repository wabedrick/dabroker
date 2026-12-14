import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'package:google_fonts/google_fonts.dart';

import 'core/config/app_config.dart';
import 'core/diagnostics/startup_metrics.dart';
import 'features/notifications/providers/push_notifications_provider.dart';
import 'core/providers/app_providers.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'features/splash/screens/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  StartupMetrics.start();
  // Only local prerequisites block the first screen. Start them together.
  final (_, sharedPreferences, appDocDir) = await (
    AppConfig.load(),
    SharedPreferences.getInstance(),
    getApplicationDocumentsDirectory(),
  ).wait;
  StartupMetrics.mark('dependencies');
  GoogleFonts.config.allowRuntimeFetching = false;

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(sharedPreferences),
        cacheDirectoryProvider.overrideWithValue(appDocDir.path),
      ],
      child: const BrokerApp(),
    ),
  );
}

class BrokerApp extends ConsumerStatefulWidget {
  const BrokerApp({super.key});

  @override
  ConsumerState<BrokerApp> createState() => _BrokerAppState();
}

class _BrokerAppState extends ConsumerState<BrokerApp> {
  void _initializeNotifications() {
    if (!mounted) return;
    ref.read(notificationServiceProvider).init();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp(
      title: 'DaBroker',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      home: SplashScreen(onReady: _initializeNotifications),
    );
  }
}
