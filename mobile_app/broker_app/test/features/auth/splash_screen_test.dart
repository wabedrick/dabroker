import 'dart:async';

import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/auth/screens/welcome_screen.dart';
import 'package:broker_app/features/home/screens/main_screen.dart';
import 'package:broker_app/features/splash/screens/splash_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:broker_app/app/router.dart';

import '../../support/routed_app.dart';

class _Session extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Session(this.sessionReady, {bool signedIn = false})
    : super(AuthState(isAuthenticated: signedIn));

  @override
  final Future<void> sessionReady;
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
  Future<void> open(
    WidgetTester tester,
    _Session Function() session, {
    Brightness brightness = Brightness.light,
    double scale = 1,
    VoidCallback? onReady,
  }) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final client = _Client();
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) => handler.resolve(
          Response(
            requestOptions: options,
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
          authStateProvider.overrideWith((_) => session()),
          dioClientProvider.overrideWithValue(client),
          optionalServicesProvider.overrideWithValue(onReady),
        ],
        child: RoutedTestApp(
          theme: ThemeData(brightness: brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: true,
            ),
            child: child!,
          ),
        ),
      ),
    );
  }

  for (final signedIn in [false, true]) {
    testWidgets(
      'restored signedIn=$signedIn opens without an artificial wait',
      (tester) async {
        final ready = Completer<void>();
        var optionalSetupCalls = 0;
        await open(
          tester,
          () => _Session(ready.future, signedIn: signedIn),
          onReady: () => optionalSetupCalls++,
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(SplashScreen), findsOneWidget);
        expect(find.byType(WelcomeScreen), findsNothing);
        expect(find.byType(MainScreen), findsNothing);
        expect(optionalSetupCalls, 0);
        ready.complete();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          find.byType(signedIn ? MainScreen : WelcomeScreen),
          findsOneWidget,
        );
        await tester.pumpAndSettle();
        expect(find.byType(SplashScreen), findsNothing);
        expect(optionalSetupCalls, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'storage failure offers retry without deleting the saved session',
    (tester) async {
      final initial = Completer<void>();
      final retry = Completer<void>();
      var attempts = 0;
      await open(
        tester,
        () => _Session(attempts++ == 0 ? initial.future : retry.future),
      );
      initial.completeError(StateError('storage unavailable'));
      await tester.pumpAndSettle();
      expect(find.text('We couldn’t open your saved session.'), findsOneWidget);
      await tester.tap(find.text('Try Again'));
      await tester.pump();
      expect(attempts, 2);
      retry.complete();
      await tester.pumpAndSettle();
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('closing during session restoration cannot navigate later', (
    tester,
  ) async {
    final ready = Completer<void>();
    await open(tester, () => _Session(ready.future));
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    ready.complete();
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets('startup fits large text in $brightness', (tester) async {
      final ready = Completer<void>();
      await open(
        tester,
        () => _Session(ready.future),
        brightness: brightness,
        scale: 2,
      );
      expect(find.text('DaBroker'), findsOneWidget);
      expect(tester.takeException(), isNull);
      ready.completeError(StateError('storage unavailable'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Try Again'));
      expect(find.text('Try Again').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
