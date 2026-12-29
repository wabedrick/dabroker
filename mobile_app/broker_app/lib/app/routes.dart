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

  /// Explore: properties, lodgings and auctions side by side in one tab.
  static const properties = '/properties';
  static String property(String id) => '$properties/${_id(id)}';
  static String propertyAuctions(String id) => '${property(id)}/auctions';
  static const lodgingsTab = '/lodgings';
  static const profile = '/profile';
  static String lodging(String id) => '$lodgingsTab/${_id(id)}';
  static const auctions = '/auctions';
  static String auction(String id) => '$auctions/${_id(id)}';
  static String booking(String id) => '/bookings/${_id(id)}';
  static String bookingChat(String bookingId, {String? title}) =>
      _q('${booking(bookingId)}/chat', {'title': title});
  static String chat(String inquiryId, {String? title}) =>
      _q('/chats/${_id(inquiryId)}', {'title': title});
  static const notifications = '/notifications';
  static const saved = '/saved';

  static const bookings = '/bookings';
  static const lodgingMap = '/lodgings/map';
  static String compare(String leftId, String rightId) =>
      _q('/compare', {'left': leftId, 'right': rightId});
  static const editProfile = '$profile/edit';
  static const deleteAccount = '$profile/delete';
  static const blockedPeople = '$profile/blocked';

  // Owners and hosts.
  static const ownerDashboard = '/owner';
  static const ownerProperties = '/owner/properties';
  static const newProperty = '$ownerProperties/new';
  static String _owned(String id) => '$ownerProperties/${_id(id)}';
  static String editProperty(String id) => '${_owned(id)}/edit';
  static String propertyRooms(String id) => '${_owned(id)}/rooms';
  static String propertyBoost(String id) => '${_owned(id)}/boost';
  static String propertyPromotions(String id) => '${_owned(id)}/promotions';
  static String newAuction(String id) => '${_owned(id)}/auction/new';
  static const ownerInquiries = '/owner/inquiries';
  static const hostLodgings = '/host/lodgings';
  static const payoutAccount = '/host/payout-account';
  static const newLodging = '$hostLodgings/new';
  static String editLodging(String id) => '$hostLodgings/${_id(id)}/edit';
  static String lodgingRooms(String id) => '$hostLodgings/${_id(id)}/rooms';
  static String reservations({String? lodgingId, String? lodgingTitle}) =>
      _q('/host/reservations', {'lodging': lodgingId, 'title': lodgingTitle});

  // Marketplace. Organizations travel as id + name.
  static String verification({
    String? kind,
    String? subject,
    int? employeeId,
  }) => _q('/marketplace/verification', {
    'kind': kind,
    'subject': subject,
    'employee': employeeId?.toString(),
  });
  static String catalog({
    String? country,
    String? organizationId,
    String? organizationName,
  }) => _q('/marketplace/catalog', {
    'country': country,
    'organization': organizationId,
    'organizationName': organizationName,
  });
  static String subscriptions({
    String? country,
    String? organizationId,
    String? organizationName,
  }) => _q('/marketplace/subscriptions', {
    'country': country,
    'organization': organizationId,
    'organizationName': organizationName,
  });
  static const billing = '/marketplace/billing';
  static String statistics({required String country, String? organization}) =>
      _q('/marketplace/statistics', {
        'country': country,
        'organization': organization,
      });
  static const organizations = '/marketplace/organizations';
  static String organizationMembers(String id, {String? name}) =>
      _q('$organizations/${_id(id)}/members', {'name': name});
  static String listingSelection({
    required String country,
    String? organization,
  }) => _q('/marketplace/listing-selection', {
    'country': country,
    'organization': organization,
  });

  // Staff (admin and super admin) only.
  static const admin = '/admin';
  static String adminReview({String? propertyId, String? lodgingId}) =>
      _q('$admin/review', {'property': propertyId, 'lodging': lodgingId});
  static const adminDeletions = '$admin/deletions';
  static String adminReports({String? report}) =>
      _q('$admin/reports', {'report': report});
  static const adminProperties = '$admin/properties';
  static const adminLodgings = '$admin/lodgings';
  static const adminUsers = '$admin/users';
  static const moderationLogs = '$admin/moderation-logs';

  static bool isStaffOnly(String path) =>
      path == admin || path.startsWith('$admin/');

  /// Paths that need a signed-in account. Signed-out users are sent to sign
  /// in and brought back afterwards.
  static const accountOnlyPrefixes = [
    bookings,
    '/chats',
    notifications,
    saved,
    '/profile',
    ownerDashboard,
    '/host',
    '/marketplace',
    admin,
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
