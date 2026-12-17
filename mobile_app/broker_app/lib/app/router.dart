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
  final router = GoRouter(
    initialLocation: initialLocation,
    observers: observers,
    refreshListenable: session,
    redirect: (context, state) => redirectFor(
      location: state.uri,
      signedIn: ref.read(authStateProvider).isAuthenticated,
      signedOutSinceLastCheck: session.takeSignOut(),
      sessionRestored: session.restored,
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
      GoRoute(
        path: AppRoutes.home,
        pageBuilder: (context, state) =>
            const NoTransitionPage(child: MainScreen()),
        // Children keep the main tabs underneath, so back from a page opened
        // by a link returns to the app instead of closing it.
        routes: [
          GoRoute(
            path: 'properties/:id',
            builder: (context, state) => PropertyDetailScreen(
              propertyId: state.pathParameters['id']!,
              initialProperty: state.extra is Property
                  ? state.extra! as Property
                  : null,
            ),
            routes: [
              GoRoute(
                path: 'auctions',
                builder: (context, state) =>
                    AuctionListScreen(propertyId: state.pathParameters['id']),
              ),
            ],
          ),
          GoRoute(
            path: 'lodgings/:id',
            builder: (context, state) => LodgingDetailScreen(
              lodgingId: state.pathParameters['id']!,
              initialLodging: state.extra is Lodging
                  ? state.extra! as Lodging
                  : null,
            ),
          ),
          GoRoute(
            path: 'auctions',
            builder: (context, state) => const AuctionListScreen(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (context, state) => AuctionDetailScreen(
                  auctionPublicId: state.pathParameters['id']!,
                ),
              ),
            ],
          ),
          GoRoute(
            path: 'bookings/:id',
            builder: (context, state) => BookingDetailLoader(
              bookingId: state.pathParameters['id']!,
              initial: state.extra is Booking ? state.extra! as Booking : null,
            ),
            routes: [
              GoRoute(
                path: 'chat',
                builder: (context, state) => ChatScreen(
                  bookingId: state.pathParameters['id']!,
                  title: state.uri.queryParameters['title'] ?? 'Booking chat',
                ),
              ),
            ],
          ),
          GoRoute(
            path: 'chats/:id',
            builder: (context, state) => ChatScreen(
              inquiryId: state.pathParameters['id']!,
              title: state.uri.queryParameters['title'] ?? 'Conversation',
            ),
          ),
          GoRoute(
            path: 'notifications',
            builder: (context, state) => const NotificationScreen(),
          ),
          GoRoute(
            path: 'saved',
            builder: (context, state) => const SavedListingsScreen(),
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
