import 'package:broker_app/core/auth/auth_repository.dart';
import 'package:broker_app/core/storage/storage_service.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/auth/screens/email_verification_screen.dart';
import 'package:broker_app/features/auth/screens/login_screen.dart';
import 'package:broker_app/features/auth/screens/reset_password_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/routed_app.dart';
import 'package:mocktail/mocktail.dart';

class _Repository extends Mock implements AuthRepository {}

class _Storage extends Mock implements StorageService {}

void main() {
  late _Repository repository;
  late AuthStateNotifier notifier;

  Future<void> openScreen(
    WidgetTester tester, {
    String identifier = 'alice@example.com',
    String purpose = 'registration',
  }) async {
    tester.view.physicalSize = const Size(320, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    repository = _Repository();
    final storage = _Storage();
    when(storage.getAuthToken).thenAnswer((_) async => null);
    notifier = AuthStateNotifier(repository, storage);
    await notifier.sessionReady;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((ref) => notifier),
          startRouterAt(
            EmailVerificationScreen(identifier: identifier, purpose: purpose),
          ),
        ],
        child: const RoutedTestApp(),
      ),
    );
  }

  Future<void> enterCode(WidgetTester tester, String code) async {
    for (var index = 0; index < code.length; index++) {
      await tester.enterText(find.byType(TextFormField).at(index), code[index]);
    }
  }

  testWidgets('shows inbox and spam guidance and waits for Verify Email', (
    tester,
  ) async {
    await openScreen(tester);
    expect(find.text('Email Verification'), findsOneWidget);
    expect(find.textContaining('inbox or spam folder'), findsOneWidget);
    expect(find.textContaining('alice@example.com'), findsOneWidget);
    when(
      () => repository.verifyOtp(
        identifier: 'alice@example.com',
        otp: '123456',
        purpose: 'registration',
      ),
    ).thenAnswer((_) async {});
    await enterCode(tester, '123456');
    verifyNever(
      () => repository.verifyOtp(
        identifier: 'alice@example.com',
        otp: '123456',
        purpose: 'registration',
      ),
    );
    final verifyButton = find.widgetWithText(ElevatedButton, 'Verify Email');
    await tester.ensureVisible(verifyButton);
    await tester.tap(verifyButton);
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(notifier.state.isAuthenticated, isFalse);
  });

  testWidgets('resend clears old code and displays rate limit errors', (
    tester,
  ) async {
    await openScreen(tester);
    when(
      () => repository.resendOtp(
        identifier: 'alice@example.com',
        purpose: 'registration',
      ),
    ).thenAnswer((_) async {});
    await enterCode(tester, '123');
    final resendButton = find.widgetWithText(TextButton, 'Resend Email');
    await tester.ensureVisible(resendButton);
    await tester.tap(resendButton);
    await tester.pumpAndSettle();
    for (final field in tester.widgetList<TextFormField>(
      find.byType(TextFormField),
    )) {
      expect(field.controller!.text, isEmpty);
    }
    expect(
      find.text('A new code has been sent to your email.'),
      findsOneWidget,
    );
    when(
      () => repository.resendOtp(
        identifier: 'alice@example.com',
        purpose: 'registration',
      ),
    ).thenThrow('Too many requests. Please wait a moment and try again.');
    await tester.pump(const Duration(seconds: 5));
    await tester
        .pumpAndSettle(); // Finish the floating notice's exit animation.
    await tester.ensureVisible(resendButton);
    await tester.tap(resendButton);
    await tester.pumpAndSettle();
    expect(
      find.text('Too many requests. Please wait a moment and try again.'),
      findsOneWidget,
    );
  });

  testWidgets('incomplete and rejected codes keep the user on verification', (
    tester,
  ) async {
    await openScreen(tester);
    final verifyButton = find.widgetWithText(ElevatedButton, 'Verify Email');
    await tester.ensureVisible(verifyButton);
    await tester.tap(verifyButton);
    await tester.pumpAndSettle();
    expect(
      find.text("Enter the complete 6-digit code from your email."),
      findsOneWidget,
    );
    when(
      () => repository.verifyOtp(
        identifier: 'alice@example.com',
        otp: '123456',
        purpose: 'registration',
      ),
    ).thenThrow('Invalid or expired OTP code.');
    await enterCode(tester, '123456');
    await tester.ensureVisible(verifyButton);
    await tester.tap(verifyButton);
    await tester.pumpAndSettle();
    expect(find.byType(EmailVerificationScreen), findsOneWidget);
    expect(find.text('Invalid or expired OTP code.'), findsOneWidget);
    expect(notifier.state.isAuthenticated, isFalse);
  });

  testWidgets('phone sign-in recovery directs users to their account email', (
    tester,
  ) async {
    await openScreen(
      tester,
      identifier: '+256700000001',
      purpose: 'password_reset',
    );
    expect(
      find.textContaining('email address associated with your account'),
      findsOneWidget,
    );
    await enterCode(tester, '123456');
    final verifyButton = find.widgetWithText(ElevatedButton, 'Verify Email');
    await tester.ensureVisible(verifyButton);
    await tester.tap(verifyButton);
    await tester.pumpAndSettle();
    final reset = tester.widget<ResetPasswordScreen>(
      find.byType(ResetPasswordScreen),
    );
    expect(reset.identifier, '+256700000001');
    expect(reset.otp, '123456');
  });

  testWidgets('an administrator finishes signing in with the emailed code', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    repository = _Repository();
    final storage = _Storage();
    when(storage.getAuthToken).thenAnswer((_) async => null);
    notifier = AuthStateNotifier(repository, storage);
    await notifier.sessionReady;
    Future<AuthResponse> signIn(String? code, {bool trust = false}) =>
        repository.login(
          identifier: 'admin@example.com',
          password: 'secret-pass',
          code: code,
          trustDevice: trust,
        );
    when(() => signIn(null)).thenThrow('LOGIN_CODE_REQUIRED');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((ref) => notifier),
          startRouterAt(const LoginScreen(from: '/test-start')),
        ],
        child: const RoutedTestApp(),
      ),
    );
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'admin@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'secret-pass');
    await tester.pump();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
    await tester.pumpAndSettle();
    expect(find.text('Sign-in Code'), findsOneWidget);

    // Being asked for the code again means a new one was sent.
    final resend = find.widgetWithText(TextButton, 'Resend Email');
    await tester.ensureVisible(resend);
    await tester.tap(resend);
    await tester.pumpAndSettle();
    expect(
      find.text('A new code has been sent to your email.'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    when(() => signIn('123456')).thenThrow('Invalid or expired OTP code.');
    await enterCode(tester, '123456');
    final verifyButton = find.widgetWithText(ElevatedButton, 'Verify Email');
    await tester.ensureVisible(verifyButton);
    await tester.tap(verifyButton);
    await tester.pumpAndSettle();
    expect(find.text('Invalid or expired OTP code.'), findsOneWidget);
    expect(notifier.state.isAuthenticated, isFalse);

    // Trust is only asked for once the administrator ticks the box.
    final trust = find.text('Trust this device for 7 days');
    await tester.ensureVisible(trust);
    await tester.tap(trust);
    await tester.pumpAndSettle();
    when(() => signIn('123456', trust: true)).thenAnswer(
      (_) async => AuthResponse(
        message: 'Login successful.',
        token: 'token',
        data: User(
          id: 1,
          name: 'Ada Admin',
          email: 'admin@example.com',
          preferredRole: 'admin',
          status: 'active',
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
      ),
    );
    await tester.tap(verifyButton);
    await tester.pumpAndSettle();
    expect(notifier.state.isAuthenticated, isTrue);
    expect(find.byType(EmailVerificationScreen), findsNothing);
  });
}
