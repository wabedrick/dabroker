import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'package:google_fonts/google_fonts.dart';

import 'core/config/app_config.dart';
import 'core/diagnostics/startup_metrics.dart';
import 'features/safety/widgets/policy_agreement.dart';
import 'features/notifications/providers/push_notifications_provider.dart';
import 'core/providers/app_providers.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'core/widgets/failed_section.dart';
import 'core/widgets/system_navigation_inset.dart';
import 'app/router.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  StartupMetrics.start();
  if (kReleaseMode) ErrorWidget.builder = (_) => const FailedSection();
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
        // Notifications start after the first destination frame.
        optionalServicesProvider.overrideWith(
          (ref) =>
              () => ref.read(notificationServiceProvider).init(),
        ),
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
  StreamSubscription<String>? _pushOpens;

  @override
  void initState() {
    super.initState();
    // A tapped push opens its screen; sign-in and staff checks still apply
    // through the router's redirects and the server.
    _pushOpens = ref
        .read(pushOpenRequestsProvider)
        .stream
        .listen((location) => ref.read(appRouterProvider).push(location));
  }

  @override
  void dispose() {
    _pushOpens?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: 'DaBroker',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      routerConfig: ref.watch(appRouterProvider),
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: AppTheme.systemBars(Theme.of(context)),
        child: SystemNavigationInset(
          child: PolicyAgreementHost(
            navigatorKey: ref
                .read(appRouterProvider)
                .routerDelegate
                .navigatorKey,
            child: child!,
          ),
        ),
      ),
    );
  }
}
