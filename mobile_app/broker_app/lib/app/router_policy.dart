import 'routes.dart';

/// Whether [path] is an in-app location that is safe to continue to.
bool isSafeReturnPath(String? path) =>
    path != null && path.startsWith('/') && !path.startsWith('//');

/// Where the router should send the user instead of [location], or null to
/// stay. Kept free of Flutter and Riverpod so it can be tested directly.
///
/// - Until the saved session is restored, everything waits on the splash
///   screen, which then continues to the requested page (links that open
///   the app arrive before restoration).
/// - An account that was signed in and no longer is (sign-out or an expired
///   session) goes to Welcome.
/// - Account pages need a signed-in account: others are asked to sign in
///   and return afterwards.
/// - Admin pages need an active staff account; others go home (each admin
///   screen also checks access, and the server authorizes every request).
/// - A signed-in account never sees the signed-out screens; it continues to
///   the page it was heading for, or home.
String? redirectFor({
  required Uri location,
  required bool signedIn,
  required bool signedOutSinceLastCheck,
  bool sessionRestored = true,
  bool isStaff = false,
}) {
  final path = location.path;
  // Links arrive with their scheme and host (brokerapp://open/...); only the
  // in-app part is carried forward.
  final inApp = Uri(
    path: path,
    query: location.hasQuery ? location.query : null,
  ).toString();
  if (!sessionRestored) {
    if (path == AppRoutes.splash) return null;
    return Uri(
      path: AppRoutes.splash,
      queryParameters: {'from': inApp},
    ).toString();
  }
  if (signedOutSinceLastCheck && !signedIn) {
    return path == AppRoutes.welcome ? null : AppRoutes.welcome;
  }
  if (!signedIn && AppRoutes.isAccountOnly(path)) {
    return AppRoutes.loginFrom(inApp);
  }
  if (signedIn && !isStaff && AppRoutes.isStaffOnly(path)) {
    return AppRoutes.home;
  }
  if (signedIn && AppRoutes.signedOutOnly.contains(path)) {
    final from = location.queryParameters['from'];
    return isSafeReturnPath(from) ? from : AppRoutes.home;
  }
  return null;
}
