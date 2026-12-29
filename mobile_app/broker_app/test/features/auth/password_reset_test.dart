import 'package:broker_app/core/auth/auth_repository.dart';
import 'package:broker_app/core/errors/request_failure.dart';
import 'package:broker_app/core/storage/storage_service.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/auth/screens/email_verification_screen.dart';
import 'package:broker_app/features/auth/screens/forgot_password_screen.dart';
import 'package:broker_app/features/auth/screens/reset_password_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repository extends Mock implements AuthRepository {}

class _Storage extends Mock implements StorageService {}

void main() {
  late _Repository repository;

  setUp(() => repository = _Repository());

  Future<void> open(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final storage = _Storage();
    when(storage.getAuthToken).thenAnswer((_) async => null);
    final notifier = AuthStateNotifier(repository, storage);
    await notifier.sessionReady;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authStateProvider.overrideWith((ref) => notifier)],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => screen),
                ),
                child: const Text('Start'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
  }

  Future<void> submitPasswords(
    WidgetTester tester,
    String password,
    String repeated,
  ) async {
    await tester.enterText(find.byType(TextFormField).first, password);
    await tester.enterText(find.byType(TextFormField).last, repeated);
    await tester.tap(find.widgetWithText(ElevatedButton, 'Reset Password'));
    await tester.pumpAndSettle();
  }

  void whenReset(Future<void> Function() answer) => when(
    () => repository.resetPassword(
      identifier: 'alice@example.com',
      otp: '123456',
      password: 'NewPassword123',
      passwordConfirmation: 'NewPassword123',
    ),
  ).thenAnswer((_) => answer());

  testWidgets('asking for a reset does not reveal whether an account exists', (
    tester,
  ) async {
    when(
      () => repository.forgotPassword(identifier: 'alice@example.com'),
    ).thenAnswer((_) async {});
    await open(tester, const ForgotPasswordScreen());

    await tester.enterText(find.byType(TextFormField), ' alice@example.com ');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Send Email'));
    await tester.pumpAndSettle();

    expect(find.textContaining('If an account uses this email'), findsOne);
    final next = tester.widget<EmailVerificationScreen>(
      find.byType(EmailVerificationScreen),
    );
    expect(next.identifier, 'alice@example.com');
    expect(next.purpose, 'password_reset');
  });

  testWidgets('short or different passwords are not sent', (tester) async {
    await open(
      tester,
      const ResetPasswordScreen(identifier: 'alice@example.com', otp: '123456'),
    );

    await submitPasswords(tester, 'short', 'short');
    expect(find.text('Password must be at least 10 characters'), findsOne);
    await submitPasswords(tester, 'NewPassword123', 'NewPassword124');
    expect(find.text('Passwords do not match'), findsOne);

    verifyZeroInteractions(repository);
  });

  testWidgets('a new password is saved and the way back is cleared', (
    tester,
  ) async {
    whenReset(() async {});
    await open(
      tester,
      const ResetPasswordScreen(identifier: 'alice@example.com', otp: '123456'),
    );

    await submitPasswords(tester, 'NewPassword123', 'NewPassword123');

    expect(find.text('Password updated. You can now sign in.'), findsOne);
    expect(find.byType(ResetPasswordScreen), findsNothing);
  });

  testWidgets('a refused code explains why and keeps the form open', (
    tester,
  ) async {
    whenReset(
      () => Future.error(
        const RequestFailure('This code has expired.', statusCode: 422),
      ),
    );
    await open(
      tester,
      const ResetPasswordScreen(identifier: 'alice@example.com', otp: '123456'),
    );

    await submitPasswords(tester, 'NewPassword123', 'NewPassword123');

    expect(find.textContaining('This code has expired.'), findsOne);
    expect(find.byType(ResetPasswordScreen), findsOne);
  });
}
