import 'package:broker_app/app/router.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Starts the real app router on [screen], for widget tests of screens that
/// navigate by route.
Override startRouterAt(Widget screen, {List<NavigatorObserver>? observers}) =>
    appRouterProvider.overrideWith(
      (ref) => buildAppRouter(
        ref,
        initialLocation: '/test-start',
        // Screen tests start after sign-in state is known.
        waitForSession: false,
        observers: observers,
        extraRoutes: [
          GoRoute(path: '/test-start', builder: (context, state) => screen),
        ],
      ),
    );

/// Starts the real app router at [location] (for example `/` for the tabs).
Override startRouterAtPath(String location) => appRouterProvider.overrideWith(
  (ref) =>
      buildAppRouter(ref, initialLocation: location, waitForSession: false),
);

/// `MaterialApp.router` on the app router, with optional theme and builder.
class RoutedTestApp extends ConsumerWidget {
  const RoutedTestApp({super.key, this.theme, this.builder});
  final ThemeData? theme;
  final TransitionBuilder? builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    theme: theme,
    builder: builder,
    routerConfig: ref.watch(appRouterProvider),
  );
}

class _SignedIn extends StateNotifier<AuthState> implements AuthStateNotifier {
  _SignedIn(List<String> roles)
    : super(
        AuthState(
          isAuthenticated: true,
          user: User(
            id: 1,
            name: 'Signed-in account',
            email: 'account@example.invalid',
            preferredRole: roles.first,
            roles: roles,
            status: 'active',
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026),
          ),
        ),
      );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A signed-in account, for screens that the router keeps behind sign-in.
Override signedInAccount({List<String> roles = const ['seller']}) =>
    authStateProvider.overrideWith((ref) => _SignedIn(roles));
