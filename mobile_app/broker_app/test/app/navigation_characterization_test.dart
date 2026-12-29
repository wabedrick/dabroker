// Behaviour the routing migration must preserve. These tests drive the real
// app shell (BrokerApp) and must pass before and after each routing step.
import 'dart:async';

import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/notifications/notification_service.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/auth/screens/login_screen.dart';
import 'package:broker_app/features/auth/screens/welcome_screen.dart';
import 'package:broker_app/features/bookings/screens/booking_list_screen.dart';
import 'package:broker_app/features/home/screens/main_screen.dart';
import 'package:broker_app/features/home/screens/marketplace_home_screen.dart';
import 'package:broker_app/features/saved_listings/screens/saved_listings_screen.dart';
import 'package:broker_app/features/notifications/providers/push_notifications_provider.dart';
import 'package:broker_app/main.dart';
import 'package:broker_app/app/router.dart';
import 'package:broker_app/features/properties/screens/property_detail_screen.dart';
import 'package:broker_app/features/notifications/screens/notification_screen.dart';
import 'package:broker_app/features/lodgings/screens/lodging_detail_screen.dart';
import 'package:broker_app/features/lodgings/screens/lodging_list_screen.dart';
import 'package:broker_app/features/profile/screens/profile_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Notifications extends Mock implements NotificationService {}

User _user() => User(
  id: 1,
  name: 'Account holder',
  email: 'account@example.invalid',
  preferredRole: 'buyer',
  roles: const ['buyer'],
  status: 'active',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth({bool signedIn = false})
    : super(
        signedIn
            ? AuthState(user: _user(), isAuthenticated: true)
            : AuthState(),
      );
  @override
  final Future<void> sessionReady = Future.value();

  @override
  Future<bool> login({
    required String identifier,
    required String password,
    String? code,
    bool trustDevice = false,
  }) async {
    state = AuthState(user: _user(), isAuthenticated: true);
    return true;
  }

  @override
  Future<void> logout() async => state = AuthState();

  @override
  void handleSessionExpired() => state = AuthState();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Client implements DioClient {
  @override
  final dio = Dio(BaseOptions(baseUrl: 'https://example.invalid'));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late List<String> requests;
  late _Auth auth;

  Future<void> start(
    WidgetTester tester, {
    bool signedIn = false,
    String? link,
    String? appearance,
  }) async {
    SharedPreferences.setMockInitialValues({'appearance_mode': ?appearance});
    FlutterSecureStorage.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    requests = [];
    auth = _Auth(signedIn: signedIn);
    final client = _Client();
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options.path);
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'data': <dynamic>[],
                'meta': {'current_page': 1, 'last_page': 1, 'total': 0},
              },
            ),
          );
        },
      ),
    );
    final notifications = _Notifications();
    when(() => notifications.init()).thenAnswer((_) async {});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
          cacheDirectoryProvider.overrideWithValue('.'),
          dioClientProvider.overrideWithValue(client),
          authStateProvider.overrideWith((ref) => auth),
          notificationServiceProvider.overrideWithValue(notifications),
          if (link != null)
            appRouterProvider.overrideWith(
              (ref) => buildAppRouter(ref, initialLocation: link),
            ),
        ],
        child: const BrokerApp(),
      ),
    );
    // Bundled fonts load asynchronously; let them finish before asserting.
    GoogleFonts.config.allowRuntimeFetching = false;
    await tester.runAsync(GoogleFonts.pendingFonts);
    await tester.pumpAndSettle();
  }

  bool canGoBack(WidgetTester tester, Type screen) =>
      Navigator.of(tester.element(find.byType(screen))).canPop();

  testWidgets('a signed-out start opens Welcome with nothing behind it', (
    tester,
  ) async {
    await start(tester);
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(canGoBack(tester, WelcomeScreen), isFalse);
  });

  for (final brightness in Brightness.values) {
    testWidgets('clock and battery icons show on every page, $brightness', (
      tester,
    ) async {
      final readable = brightness == Brightness.dark
          ? Brightness.light
          : Brightness.dark;
      Brightness? icons() => SystemChrome.latestStyle?.statusBarIconBrightness;

      await start(tester, appearance: brightness.name);
      // White over Welcome's dark photo.
      expect(icons(), Brightness.light);
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      expect(icons(), readable);
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(icons(), Brightness.light);
      await tester.tap(find.text('Browse as Guest'));
      await tester.pumpAndSettle();
      for (final tab in ['Home', 'Explore']) {
        await tester.tap(find.text(tab));
        await tester.pumpAndSettle();
        expect(icons(), readable, reason: tab);
        // The strip under the tabs matches them instead of turning black.
        expect(
          SystemChrome.latestStyle?.systemNavigationBarColor,
          Theme.of(
            tester.element(find.byType(NavigationBar)),
          ).navigationBarTheme.backgroundColor,
          reason: tab,
        );
      }
    });
  }

  testWidgets('a signed-in start opens the main tabs with nothing behind', (
    tester,
  ) async {
    await start(tester, signedIn: true);
    expect(find.byType(MainScreen), findsOneWidget);
    expect(canGoBack(tester, MainScreen), isFalse);
  });

  testWidgets('guests browse the tabs and Profile asks them to sign in', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.text('Browse as Guest'));
    await tester.pumpAndSettle();
    expect(find.byType(MainScreen), findsOneWidget);
    expect(canGoBack(tester, MainScreen), isFalse);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.byType(MainScreen), findsOneWidget);
  });

  testWidgets('signing in replaces the sign-in screens with the main tabs', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'account@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'Password123!');
    final submit = find.widgetWithText(ElevatedButton, 'Sign In');
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.byType(MainScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
    expect(canGoBack(tester, MainScreen), isFalse);
  });

  testWidgets('signing out returns to Welcome with nothing behind it', (
    tester,
  ) async {
    await start(tester, signedIn: true);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Log out'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('Log out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(canGoBack(tester, WelcomeScreen), isFalse);
  });

  testWidgets('switching tabs keeps each tab instead of reloading it', (
    tester,
  ) async {
    await start(tester, signedIn: true);
    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lodgings'));
    await tester.pumpAndSettle();
    final lodgingLoads = requests.where((p) => p == '/lodgings').length;
    expect(lodgingLoads, greaterThan(0));
    await tester.tap(find.text('Properties'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lodgings'));
    await tester.pumpAndSettle();
    expect(requests.where((p) => p == '/lodgings').length, lodgingLoads);

    // Leaving Explore and returning keeps the list that was being browsed.
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.explore_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(LodgingListScreen), findsOneWidget);
    expect(requests.where((p) => p == '/lodgings').length, lodgingLoads);
  });

  testWidgets('back from another tab returns to Home before leaving', (
    tester,
  ) async {
    await start(tester, signedIn: true);
    expect(find.byType(MarketplaceHomeScreen), findsOneWidget);
    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();
    expect(find.byType(MarketplaceHomeScreen), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(MarketplaceHomeScreen), findsOneWidget);
  });

  testWidgets('Saved and Bookings are tabs that keep themselves up to date', (
    tester,
  ) async {
    await start(tester, signedIn: true);
    int loads(String path) => requests.where((p) => p == path).length;
    for (final (label, screen, path) in [
      ('Saved', SavedListingsScreen, '/favorites/properties'),
      ('Bookings', BookingListScreen, '/bookings'),
    ]) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.byType(screen), findsOneWidget);
      expect(find.byType(NavigationBar).hitTestable(), findsOneWidget);
      final before = loads(path);
      expect(before, greaterThan(0));
      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(loads(path), before + 1);
    }
  });

  for (final (label, screen) in [
    ('Saved', SavedListingsScreen),
    ('Bookings', BookingListScreen),
  ]) {
    testWidgets('a guest who signs in from $label lands on it', (tester) async {
      await start(tester);
      await tester.tap(find.text('Browse as Guest'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'account@example.com',
      );
      await tester.enterText(find.byType(TextFormField).at(1), 'Password123!');
      final submit = find.widgetWithText(ElevatedButton, 'Sign In');
      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.byType(screen), findsOneWidget);
    });
  }

  // New in the router migration (previously the user stayed on the page).
  testWidgets('an expired session returns to Welcome with nothing behind', (
    tester,
  ) async {
    await start(tester, signedIn: true);
    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();
    auth.handleSessionExpired();
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(MainScreen), findsNothing);
    expect(canGoBack(tester, WelcomeScreen), isFalse);
  });

  testWidgets('guests who never signed in are not sent to Welcome', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.text('Browse as Guest'));
    await tester.pumpAndSettle();
    auth.handleSessionExpired();
    await tester.pumpAndSettle();
    expect(find.byType(MainScreen), findsOneWidget);
  });

  testWidgets('a link opens its page with the main tabs behind it', (
    tester,
  ) async {
    await start(tester, link: '/properties/property-7');
    expect(find.byType(PropertyDetailScreen), findsOneWidget);
    expect(requests, contains('/properties/property-7'));
    Navigator.of(tester.element(find.byType(PropertyDetailScreen))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(MainScreen), findsOneWidget);
  });

  testWidgets('an account link asks a guest to sign in and then opens it', (
    tester,
  ) async {
    await start(tester, link: '/notifications');
    expect(find.byType(LoginScreen), findsOneWidget);
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'account@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'Password123!');
    final submit = find.widgetWithText(ElevatedButton, 'Sign In');
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.byType(NotificationScreen), findsOneWidget);
  });

  testWidgets('a lodging link opens over the Lodgings tab', (tester) async {
    await start(tester, link: '/lodgings/stay-3');
    expect(find.byType(LodgingDetailScreen), findsOneWidget);
    // Detail pages cover the bottom bar.
    expect(find.byType(NavigationBar).hitTestable(), findsNothing);
    Navigator.of(tester.element(find.byType(LodgingDetailScreen))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(LodgingListScreen), findsOneWidget);
    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(bar.selectedIndex, 1);
  });

  testWidgets('a guest who signs in from Profile lands on their profile', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.text('Browse as Guest'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'account@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'Password123!');
    final submit = find.widgetWithText(ElevatedButton, 'Sign In');
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
  });
}
