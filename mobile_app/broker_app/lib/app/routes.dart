import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Route paths. Screens navigate with these instead of constructing other
/// screens, so screens do not import each other.
abstract final class AppRoutes {
  static const splash = '/splash';
  static const welcome = '/welcome';
  static const home = '/';
  static const login = '/login';

  /// Sign-in, returning to [from] afterwards when it is set.
  static String loginFrom(String? from) => from == null
      ? login
      : Uri(path: login, queryParameters: {'from': from}).toString();

  /// Screens the signed-out flow uses; signed-in accounts skip them.
  static const signedOutOnly = {welcome, login};
}

/// Replaces everything on screen with [location]: closes pages opened on top
/// of the current route, then navigates. Used when the account changes
/// (sign-in, sign-out) so no stale page stays behind.
void replaceStackWith(BuildContext context, String location) {
  final router = GoRouter.of(context);
  Navigator.of(context).popUntil((route) => route.isFirst);
  router.go(location);
}
