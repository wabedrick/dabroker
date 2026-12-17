import 'routes.dart';

/// Where the router should send the user instead of [location], or null to
/// stay. Kept free of Flutter and Riverpod so it can be tested directly.
///
/// - An account that was signed in and no longer is (sign-out or an expired
///   session) goes to Welcome.
/// - A signed-in account never sees the signed-out screens; it continues to
///   the page it was heading for, or home.
String? redirectFor({
  required Uri location,
  required bool signedIn,
  required bool signedOutSinceLastCheck,
}) {
  if (signedOutSinceLastCheck && !signedIn) {
    return location.path == AppRoutes.welcome ? null : AppRoutes.welcome;
  }
  if (signedIn && AppRoutes.signedOutOnly.contains(location.path)) {
    final from = location.queryParameters['from'];
    return from != null && from.startsWith('/') && !from.startsWith('//')
        ? from
        : AppRoutes.home;
  }
  return null;
}
