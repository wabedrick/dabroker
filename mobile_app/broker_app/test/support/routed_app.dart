import 'package:broker_app/app/router.dart';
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
