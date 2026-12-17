import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/auth/screens/login_screen.dart';
import 'package:broker_app/features/auth/screens/welcome_screen.dart';
import 'package:broker_app/features/home/screens/main_screen.dart';
import 'package:broker_app/features/splash/screens/splash_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'router_policy.dart';
import 'routes.dart';

/// The app's route table. This is the only place that imports screens to
/// build routes.
final appRouterProvider = Provider<GoRouter>(buildAppRouter);

/// Builds the router. Tests can start elsewhere with [initialLocation] and
/// [extraRoutes] while keeping the real route table and policy.
GoRouter buildAppRouter(
  Ref ref, {
  String initialLocation = AppRoutes.splash,
  List<RouteBase> extraRoutes = const [],
  List<NavigatorObserver>? observers,
}) {
  final session = _SessionChanges(ref);
  final router = GoRouter(
    initialLocation: initialLocation,
    observers: observers,
    refreshListenable: session,
    redirect: (context, state) => redirectFor(
      location: state.uri,
      signedIn: ref.read(authStateProvider).isAuthenticated,
      signedOutSinceLastCheck: session.takeSignOut(),
    ),
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        pageBuilder: (context, state) => NoTransitionPage(
          child: SplashScreen(onReady: _startOptionalServices(ref)),
        ),
      ),
      GoRoute(
        path: AppRoutes.welcome,
        pageBuilder: (context, state) =>
            const NoTransitionPage(child: WelcomeScreen()),
      ),
      GoRoute(
        path: AppRoutes.home,
        pageBuilder: (context, state) =>
            const NoTransitionPage(child: MainScreen()),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) =>
            LoginScreen(from: state.uri.queryParameters['from']),
      ),
      ...extraRoutes,
    ],
  );
  ref.onDispose(() {
    router.dispose();
    session.dispose();
  });
  return router;
}

/// Optional services (notifications) start after the first destination
/// frame; supplied by the app so this file does not depend on them.
final optionalServicesProvider = Provider<VoidCallback?>((ref) => null);

VoidCallback? _startOptionalServices(Ref ref) =>
    ref.read(optionalServicesProvider);

/// Notifies the router when the account signs in or out, and remembers a
/// sign-out until the redirect has acted on it.
class _SessionChanges extends ChangeNotifier {
  _SessionChanges(Ref ref) {
    ref.listen<bool>(
      authStateProvider.select((state) => state.isAuthenticated),
      (previous, next) {
        if (previous == true && !next) _signedOut = true;
        notifyListeners();
      },
    );
  }
  bool _signedOut = false;

  bool takeSignOut() {
    final value = _signedOut;
    _signedOut = false;
    return value;
  }
}
