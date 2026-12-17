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

  static String _q(String path, Map<String, String?> query) {
    final values = {
      for (final entry in query.entries)
        if (entry.value != null && entry.value!.isNotEmpty)
          entry.key: entry.value!,
    };
    return Uri(
      path: path,
      queryParameters: values.isEmpty ? null : values,
    ).toString();
  }

  static String _id(String id) => Uri.encodeComponent(id);

  static String property(String id) => '/properties/${_id(id)}';
  static String propertyAuctions(String id) => '${property(id)}/auctions';
  static String lodging(String id) => '/lodgings/${_id(id)}';
  static const auctions = '/auctions';
  static String auction(String id) => '$auctions/${_id(id)}';
  static String booking(String id) => '/bookings/${_id(id)}';
  static String bookingChat(String bookingId, {String? title}) =>
      _q('${booking(bookingId)}/chat', {'title': title});
  static String chat(String inquiryId, {String? title}) =>
      _q('/chats/${_id(inquiryId)}', {'title': title});
  static const notifications = '/notifications';
  static const saved = '/saved';

  /// Paths that need a signed-in account. Signed-out users are sent to sign
  /// in and brought back afterwards.
  static const accountOnlyPrefixes = [
    '/bookings',
    '/chats',
    notifications,
    saved,
  ];

  static bool isAccountOnly(String path) => accountOnlyPrefixes.any(
    (prefix) => path == prefix || path.startsWith('$prefix/'),
  );
}

/// Replaces everything on screen with [location]: closes pages opened on top
/// of the current route, then navigates. Used when the account changes
/// (sign-in, sign-out) so no stale page stays behind.
void replaceStackWith(BuildContext context, String location) {
  final router = GoRouter.of(context);
  Navigator.of(context).popUntil((route) => route.isFirst);
  router.go(location);
}
