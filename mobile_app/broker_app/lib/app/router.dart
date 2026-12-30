import 'package:broker_app/features/lodgings/screens/lodging_list_screen.dart';
import 'package:broker_app/features/admin/screens/content_reports_screen.dart';
import 'package:broker_app/features/profile/screens/delete_account_screen.dart';
import 'package:broker_app/features/profile/screens/profile_screen.dart';
import 'package:broker_app/features/safety/screens/blocked_people_screen.dart';
import 'package:broker_app/features/properties/screens/property_list_screen.dart';
import 'package:broker_app/core/auth/administration_access.dart';
import 'package:broker_app/features/admin/screens/admin_dashboard_screen.dart';
import 'package:broker_app/features/admin/screens/admin_lodging_list_screen.dart';
import 'package:broker_app/features/admin/screens/admin_property_list_screen.dart';
import 'package:broker_app/features/admin/screens/admin_review_screen.dart';
import 'package:broker_app/features/admin/screens/moderation_logs_screen.dart';
import 'package:broker_app/features/admin/screens/user_management_screen.dart';
import 'package:broker_app/features/auctions/screens/create_auction_screen.dart';
import 'package:broker_app/features/bookings/screens/booking_list_screen.dart';
import 'package:broker_app/features/bookings/screens/host_booking_list_screen.dart';
import 'package:broker_app/features/bookings/screens/payout_account_screen.dart';
import 'package:broker_app/features/inquiries/screens/owner_inquiry_list_screen.dart';
import 'package:broker_app/features/lodgings/screens/add_lodging_screen.dart';
import 'package:broker_app/features/lodgings/screens/host_lodging_list_screen.dart';
import 'package:broker_app/features/lodgings/screens/host_lodging_room_list_screen.dart';
import 'package:broker_app/features/lodgings/screens/lodging_map_screen.dart';
import 'package:broker_app/features/lodgings/widgets/lodging_record_loader.dart';
import 'package:broker_app/features/marketplace/models/listing_organization.dart';
import 'package:broker_app/features/marketplace/screens/billing_history_screen.dart';
import 'package:broker_app/features/marketplace/screens/listing_selection_screen.dart';
import 'package:broker_app/features/marketplace/screens/marketplace_catalog_screen.dart';
import 'package:broker_app/features/marketplace/screens/marketplace_verification_screen.dart';
import 'package:broker_app/features/marketplace/screens/organizations_screen.dart';
import 'package:broker_app/features/marketplace/screens/owner_dashboard_screen.dart';
import 'package:broker_app/features/marketplace/screens/owner_statistics_screen.dart';
import 'package:broker_app/features/marketplace/screens/promotion_packages_screen.dart';
import 'package:broker_app/features/marketplace/screens/property_boost_screen.dart';
import 'package:broker_app/features/marketplace/screens/subscriptions_screen.dart';
import 'package:broker_app/features/marketplace/widgets/digital_purchases_gate.dart';
import 'package:broker_app/features/profile/screens/edit_profile_screen.dart';
import 'package:broker_app/features/properties/screens/add_property_screen.dart';
import 'package:broker_app/features/properties/screens/compare_properties_screen.dart';
import 'package:broker_app/features/properties/screens/manage_rooms_screen.dart';
import 'package:broker_app/features/properties/screens/owner_property_list_screen.dart';
import 'package:broker_app/features/properties/widgets/property_record_loader.dart';
import 'package:broker_app/data/models/booking.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/auctions/screens/auction_detail_screen.dart';
import 'package:broker_app/features/auctions/screens/auction_list_screen.dart';
import 'package:broker_app/features/bookings/screens/booking_detail_screen.dart';
import 'package:broker_app/features/inquiries/screens/chat_screen.dart';
import 'package:broker_app/features/lodgings/screens/lodging_detail_screen.dart';
import 'package:broker_app/features/notifications/screens/notification_screen.dart';
import 'package:broker_app/features/properties/screens/property_detail_screen.dart';
import 'package:broker_app/features/saved_listings/screens/saved_listings_screen.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/auth/screens/login_screen.dart';
import 'package:broker_app/features/auth/screens/welcome_screen.dart';
import 'package:broker_app/features/home/screens/main_screen.dart';
import 'package:broker_app/features/home/screens/marketplace_home_screen.dart';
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
  bool waitForSession = true,
}) {
  final session = _SessionChanges(ref, waitForSession: waitForSession);
  // Pages outside the tabs open on the root navigator, covering the bottom
  // bar; each tab keeps its own state underneath.
  final rootKey = GlobalKey<NavigatorState>();
  final router = GoRouter(
    navigatorKey: rootKey,
    initialLocation: initialLocation,
    observers: observers,
    refreshListenable: session,
    redirect: (context, state) => redirectFor(
      location: state.uri,
      signedIn: ref.read(authStateProvider).isAuthenticated,
      signedOutSinceLastCheck: session.takeSignOut(),
      sessionRestored: session.restored,
      isStaff: canAccessAdministration(ref.read(authStateProvider).user),
    ),
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        pageBuilder: (context, state) => NoTransitionPage(
          child: SplashScreen(
            onReady: _startOptionalServices(ref),
            from: state.uri.queryParameters['from'],
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.welcome,
        pageBuilder: (context, state) =>
            const NoTransitionPage(child: WelcomeScreen()),
      ),
      _tabs(
        builder: (shell) => MainScreen(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => const MarketplaceHomeScreen(),
                routes: _onRoot(rootKey, [
                  GoRoute(
                    path: 'chats/:id',
                    builder: (context, state) => ChatScreen(
                      inquiryId: state.pathParameters['id']!,
                      title:
                          state.uri.queryParameters['title'] ?? 'Conversation',
                    ),
                  ),
                  GoRoute(
                    path: 'compare',
                    builder: (context, state) {
                      final pair = state.extra is (Property, Property)
                          ? state.extra! as (Property, Property)
                          : null;
                      final query = state.uri.queryParameters;
                      return PropertyRecordLoader(
                        propertyId: query['left'] ?? '',
                        initial: pair?.$1,
                        title: 'Compare properties',
                        builder: (left) => PropertyRecordLoader(
                          propertyId: query['right'] ?? '',
                          initial: pair?.$2,
                          title: 'Compare properties',
                          builder: (right) =>
                              ComparePropertiesScreen(left: left, right: right),
                        ),
                      );
                    },
                  ),
                  ..._ownerRoutes,
                  ..._marketplaceRoutes,
                  _adminRoutes,
                  GoRoute(
                    path: 'notifications',
                    builder: (context, state) => const NotificationScreen(),
                  ),
                ]),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              _tabs(
                builder: (shell) => shell,
                branches: [
                  StatefulShellBranch(
                    routes: [
                      GoRoute(
                        path: AppRoutes.properties,
                        builder: (context, state) => const PropertyListScreen(),
                        routes: _onRoot(rootKey, [
                          GoRoute(
                            path: ':id',
                            builder: (context, state) => PropertyDetailScreen(
                              propertyId: state.pathParameters['id']!,
                              initialProperty: state.extra is Property
                                  ? state.extra! as Property
                                  : null,
                            ),
                            routes: [
                              GoRoute(
                                path: 'auctions',
                                builder: (context, state) => AuctionListScreen(
                                  propertyId: state.pathParameters['id'],
                                ),
                              ),
                            ],
                          ),
                        ]),
                      ),
                    ],
                  ),
                  StatefulShellBranch(
                    routes: [
                      GoRoute(
                        path: AppRoutes.lodgingsTab,
                        builder: (context, state) => const LodgingListScreen(),
                        routes: _onRoot(rootKey, [
                          GoRoute(
                            path: 'map',
                            builder: (context, state) =>
                                const LodgingMapScreen(),
                          ),
                          GoRoute(
                            path: ':id',
                            builder: (context, state) => LodgingDetailScreen(
                              lodgingId: state.pathParameters['id']!,
                              initialLodging: _lodging(state),
                            ),
                          ),
                        ]),
                      ),
                    ],
                  ),
                  StatefulShellBranch(
                    routes: [
                      GoRoute(
                        path: AppRoutes.auctions,
                        builder: (context, state) => const AuctionListScreen(),
                        routes: _onRoot(rootKey, [
                          GoRoute(
                            path: ':id',
                            builder: (context, state) => AuctionDetailScreen(
                              auctionPublicId: state.pathParameters['id']!,
                            ),
                          ),
                        ]),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.saved,
                builder: (context, state) => const SavedListingsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.bookings,
                builder: (context, state) => const BookingListScreen(),
                routes: _onRoot(rootKey, [
                  GoRoute(
                    path: ':id',
                    builder: (context, state) => BookingDetailLoader(
                      bookingId: state.pathParameters['id']!,
                      initial: state.extra is Booking
                          ? state.extra! as Booking
                          : null,
                    ),
                    routes: [
                      GoRoute(
                        path: 'chat',
                        builder: (context, state) => ChatScreen(
                          bookingId: state.pathParameters['id']!,
                          title:
                              state.uri.queryParameters['title'] ??
                              'Booking chat',
                        ),
                      ),
                    ],
                  ),
                ]),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                builder: (context, state) => const ProfileScreen(),
                routes: _onRoot(rootKey, [
                  GoRoute(
                    path: 'edit',
                    builder: (context, state) =>
                        const CurrentAccountEditProfile(),
                  ),
                  GoRoute(
                    path: 'delete',
                    builder: (context, state) => const DeleteAccountScreen(),
                  ),
                  GoRoute(
                    path: 'blocked',
                    builder: (context, state) => const BlockedPeopleScreen(),
                  ),
                ]),
              ),
            ],
          ),
        ],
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
  _SessionChanges(Ref ref, {bool waitForSession = true}) {
    // Links can open the app before the saved session is restored.
    Future<void>? ready;
    if (waitForSession) {
      try {
        ready = ref.read(authStateProvider.notifier).sessionReady;
      } catch (_) {
        // Test doubles may not restore a session; treat it as restored.
      }
    }
    if (ready == null) {
      restored = true;
    } else {
      ready.then<void>((_) {}, onError: (_) {}).whenComplete(() {
        restored = true;
        // Restoration can finish after the app (and this router) closed.
        if (!_disposed) notifyListeners();
      });
    }
    ref.listen<bool>(
      authStateProvider.select((state) => state.isAuthenticated),
      (previous, next) {
        if (previous == true && !next) _signedOut = true;
        notifyListeners();
      },
    );
  }
  bool _signedOut = false;

  /// Whether session restoration has finished (successfully or not; the
  /// splash screen offers a retry when it failed).
  bool restored = false;

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  bool takeSignOut() {
    final value = _signedOut;
    _signedOut = false;
    return value;
  }
}

/// Tabs that each keep their pages. Hidden tabs take no part in photo
/// transitions: the same listing can be open in more than one of them.
StatefulShellRoute _tabs({
  required Widget Function(StatefulNavigationShell shell) builder,
  required List<StatefulShellBranch> branches,
}) => StatefulShellRoute(
  pageBuilder: (context, state, shell) =>
      NoTransitionPage(child: builder(shell)),
  navigatorContainerBuilder: (context, shell, children) => IndexedStack(
    index: shell.currentIndex,
    children: [
      for (final (index, child) in children.indexed)
        Offstage(
          offstage: index != shell.currentIndex,
          child: TickerMode(
            enabled: index == shell.currentIndex,
            child: HeroMode(enabled: index == shell.currentIndex, child: child),
          ),
        ),
    ],
  ),
  branches: branches,
);

Property? _property(GoRouterState state) =>
    state.extra is Property ? state.extra! as Property : null;
Lodging? _lodging(GoRouterState state) =>
    state.extra is Lodging ? state.extra! as Lodging : null;
String _id(GoRouterState state) => state.pathParameters['id']!;

ListingOrganization? _organization(Map<String, String> query) {
  final id = query['organization'];
  return id == null ? null : (id: id, name: query['organizationName'] ?? id);
}

/// Owner and host pages. Pages that edit a record accept it as `extra` and
/// load it by ID otherwise (links).
final _ownerRoutes = <RouteBase>[
  GoRoute(
    path: 'owner',
    builder: (context, state) => const OwnerDashboardScreen(),
    routes: [
      GoRoute(
        path: 'inquiries',
        builder: (context, state) => const OwnerInquiryListScreen(),
      ),
      GoRoute(
        path: 'properties',
        builder: (context, state) => const OwnerPropertyListScreen(),
        routes: [
          GoRoute(
            path: 'new',
            builder: (context, state) => const AddPropertyScreen(),
          ),
          GoRoute(
            path: ':id/edit',
            builder: (context, state) => PropertyRecordLoader(
              propertyId: _id(state),
              initial: _property(state),
              title: 'Edit property',
              builder: (property) => AddPropertyScreen(property: property),
            ),
          ),
          GoRoute(
            path: ':id/rooms',
            builder: (context, state) => PropertyRecordLoader(
              propertyId: _id(state),
              initial: _property(state),
              title: 'Rooms',
              builder: (property) => ManageRoomsScreen(property: property),
            ),
          ),
          GoRoute(
            path: ':id/boost',
            builder: (context, state) => DigitalPurchasesGate(
              child: PropertyBoostScreen(propertyId: _id(state)),
            ),
          ),
          GoRoute(
            path: ':id/promotions',
            builder: (context, state) => DigitalPurchasesGate(
              child: PromotionPackagesScreen(propertyId: _id(state)),
            ),
          ),
          GoRoute(
            path: ':id/auction/new',
            builder: (context, state) => PropertyRecordLoader(
              propertyId: _id(state),
              initial: _property(state),
              title: 'Create auction',
              builder: (property) => CreateAuctionScreen(property: property),
            ),
          ),
        ],
      ),
    ],
  ),
  GoRoute(
    path: 'host/lodgings',
    builder: (context, state) => const HostLodgingListScreen(),
    routes: [
      GoRoute(
        path: 'new',
        builder: (context, state) => const AddLodgingScreen(),
      ),
      GoRoute(
        path: ':id/edit',
        builder: (context, state) => LodgingRecordLoader(
          lodgingId: _id(state),
          initial: _lodging(state),
          title: 'Edit lodging',
          builder: (lodging) => AddLodgingScreen(lodging: lodging),
        ),
      ),
      GoRoute(
        path: ':id/rooms',
        builder: (context, state) => LodgingRecordLoader(
          lodgingId: _id(state),
          initial: _lodging(state),
          title: 'Rooms',
          builder: (lodging) => HostLodgingRoomListScreen(lodging: lodging),
        ),
      ),
    ],
  ),
  GoRoute(
    path: 'host/payout-account',
    builder: (context, state) => const PayoutAccountScreen(),
  ),
  GoRoute(
    path: 'host/reservations',
    builder: (context, state) => HostBookingListScreen(
      lodgingId: state.uri.queryParameters['lodging'],
      lodgingTitle: state.uri.queryParameters['title'],
    ),
  ),
];

final _marketplaceRoutes = <RouteBase>[
  GoRoute(
    path: 'marketplace/verification',
    builder: (context, state) {
      final query = state.uri.queryParameters;
      return MarketplaceVerificationScreen(
        kind: query['kind'] ?? 'identity',
        subject: query['subject'],
        employeeId: int.tryParse(query['employee'] ?? ''),
      );
    },
  ),
  GoRoute(
    path: 'marketplace/catalog',
    builder: (context, state) => DigitalPurchasesGate(
      child: MarketplaceCatalogScreen(
        initialCountry: state.uri.queryParameters['country'],
        initialOrganization: _organization(state.uri.queryParameters),
      ),
    ),
  ),
  GoRoute(
    path: 'marketplace/subscriptions',
    builder: (context, state) => SubscriptionsScreen(
      country: state.uri.queryParameters['country'] ?? 'UG',
      organization: _organization(state.uri.queryParameters),
    ),
  ),
  GoRoute(
    path: 'marketplace/billing',
    builder: (context, state) => const BillingHistoryScreen(),
  ),
  GoRoute(
    path: 'marketplace/statistics',
    builder: (context, state) => OwnerStatisticsScreen(
      country: state.uri.queryParameters['country'] ?? 'UG',
      organization: state.uri.queryParameters['organization'],
    ),
  ),
  GoRoute(
    path: 'marketplace/listing-selection',
    builder: (context, state) => ListingSelectionScreen(
      country: state.uri.queryParameters['country'] ?? 'UG',
      organization: state.uri.queryParameters['organization'],
    ),
  ),
  GoRoute(
    path: 'marketplace/organizations',
    builder: (context, state) => const OrganizationsScreen(),
    routes: [
      GoRoute(
        path: ':id/members',
        builder: (context, state) => OrganizationsScreen(
          organization: (
            id: _id(state),
            name: state.uri.queryParameters['name'] ?? 'Employees',
          ),
        ),
      ),
    ],
  ),
];

/// Staff pages. The router keeps other accounts out; each screen still
/// checks access and the server authorizes every request.
final _adminRoutes = GoRoute(
  path: 'admin',
  builder: (context, state) => const AdminDashboardScreen(),
  routes: [
    GoRoute(
      path: 'review',
      builder: (context, state) => AdminReviewScreen(
        propertyId: state.uri.queryParameters['property'],
        lodgingId: state.uri.queryParameters['property'] == null
            ? state.uri.queryParameters['lodging']
            : null,
      ),
    ),
    GoRoute(
      path: 'deletions',
      builder: (context, state) => const AdminReviewScreen(deletions: true),
    ),
    GoRoute(
      path: 'reports',
      builder: (context, state) {
        final report = state.uri.queryParameters['report'];
        return ContentReportsScreen(key: ValueKey(report), reportId: report);
      },
    ),
    GoRoute(
      path: 'properties',
      builder: (context, state) => const AdminPropertyListScreen(),
    ),
    GoRoute(
      path: 'lodgings',
      builder: (context, state) => const AdminLodgingListScreen(),
    ),
    GoRoute(
      path: 'users',
      builder: (context, state) => const UserManagementScreen(),
    ),
    GoRoute(
      path: 'moderation-logs',
      builder: (context, state) => const ModerationLogsScreen(),
    ),
  ],
);

/// Opens [routes] (and their children) on the root navigator.
List<RouteBase> _onRoot(
  GlobalKey<NavigatorState> rootKey,
  List<RouteBase> routes,
) => [
  for (final route in routes)
    if (route is GoRoute)
      GoRoute(
        path: route.path,
        name: route.name,
        builder: route.builder,
        pageBuilder: route.pageBuilder,
        redirect: route.redirect,
        parentNavigatorKey: rootKey,
        routes: _onRoot(rootKey, route.routes),
      )
    else
      route,
];
