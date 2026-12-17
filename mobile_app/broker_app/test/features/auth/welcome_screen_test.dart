import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/auth/screens/welcome_screen.dart';
import 'package:broker_app/features/auth/screens/login_screen.dart';
import 'package:broker_app/features/auth/screens/register_screen.dart';
import 'package:broker_app/features/home/screens/main_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/routed_app.dart';

class Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  Auth() : super(AuthState());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class Client implements DioClient {
  @override
  final dio = Dio(BaseOptions(baseUrl: 'https://example.invalid'));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class Observer extends NavigatorObserver {
  int pushed = 0;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushed++;
  }
}

void main() {
  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double scale = 1,
    Brightness brightness = Brightness.light,
    bool reduceMotion = true,
    Observer? observer,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final client = Client();
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) => handler.resolve(
          Response(
            requestOptions: request,
            statusCode: 200,
            data: {
              'data': [],
              'meta': {
                'current_page': 1,
                'last_page': 1,
                'per_page': 15,
                'total': 0,
              },
            },
          ),
        ),
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          startRouterAt(
            const WelcomeScreen(),
            observers: [if (observer != null) observer],
          ),
          authStateProvider.overrideWith((ref) => Auth()),
          dioClientProvider.overrideWithValue(client),
        ],
        child: RoutedTestApp(
          theme: ThemeData(brightness: brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: reduceMotion,
            ),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final brightness in Brightness.values) {
    for (final dimensions in [
      const Size(320, 568),
      const Size(390, 844),
      const Size(900, 400),
      const Size(1280, 800),
    ]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets(
          'welcome actions remain reachable at $dimensions, $scale, $brightness',
          (tester) async {
            await open(
              tester,
              size: dimensions,
              scale: scale,
              brightness: brightness,
            );
            for (final label in [
              'Create Account',
              'Sign In',
              'Browse as Guest',
            ]) {
              await tester.ensureVisible(find.text(label));
              await tester.pumpAndSettle();
              expect(find.text(label).hitTestable(), findsOneWidget);
              expect(tester.takeException(), isNull);
            }
            expect(find.textContaining('thousands'), findsNothing);
            expect(find.textContaining('Verified listings'), findsNothing);
            final button = tester.widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Create Account'),
            );
            final bg = button.style!.backgroundColor!.resolve({})!;
            final fg = button.style!.foregroundColor!.resolve({})!;
            final a = bg.computeLuminance(), b = fg.computeLuminance();
            expect(
              ((a > b ? a : b) + .05) / ((a > b ? b : a) + .05),
              greaterThanOrEqualTo(4.5),
            );
          },
        );
      }
    }
  }
  testWidgets(
    'create account, sign in and guest browsing retain their routes',
    (tester) async {
      await open(tester);
      await tester.ensureVisible(find.text('Create Account'));
      await tester.tap(find.text('Create Account'));
      await tester.pumpAndSettle();
      expect(find.byType(RegisterScreen), findsOneWidget);
      Navigator.of(tester.element(find.byType(RegisterScreen))).pop();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Sign In'));
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      Navigator.of(tester.element(find.byType(LoginScreen))).pop();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Browse as Guest'));
      await tester.tap(find.text('Browse as Guest'));
      await tester.pumpAndSettle();
      expect(find.byType(MainScreen), findsOneWidget);
      expect(find.byType(WelcomeScreen), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('rapid navigation cannot open the same form twice', (
    tester,
  ) async {
    final observer = Observer();
    await open(tester, observer: observer);
    await tester.ensureVisible(find.text('Create Account'));
    final navigate = tester
        .widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Create Account'),
        )
        .onPressed!;
    // Exercise two callbacks before the disabled button has rebuilt.
    navigate();
    navigate();
    await tester.pumpAndSettle();
    expect(
      observer.pushed,
      2,
    ); // Welcome route and a single registration route.
  });
  testWidgets('the short entrance completes and reduced motion is immediate', (
    tester,
  ) async {
    await open(tester, reduceMotion: false);
    expect(
      tester
          .widget<TweenAnimationBuilder<double>>(
            find.byType(TweenAnimationBuilder<double>),
          )
          .duration,
      const Duration(milliseconds: 240),
    );
    expect(find.text('Sign In').hitTestable(), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await open(tester);
    expect(
      tester
          .widget<TweenAnimationBuilder<double>>(
            find.byType(TweenAnimationBuilder<double>),
          )
          .duration,
      Duration.zero,
    );
    expect(tester.takeException(), isNull);
  });
}
