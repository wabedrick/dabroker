import 'package:broker_app/core/auth/auth_repository.dart';
import 'package:broker_app/core/storage/storage_service.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/auth/screens/email_verification_screen.dart';
import 'package:broker_app/features/auth/screens/register_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repository extends Mock implements AuthRepository {}

class _Storage extends Mock implements StorageService {}

void main() {
  testWidgets(
    'registration requires email and opens verification for that email',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = _Repository();
      final storage = _Storage();
      when(storage.getAuthToken).thenAnswer((_) async => null);
      final notifier = AuthStateNotifier(repository, storage);
      await notifier.sessionReady;
      when(
        () => repository.register(
          name: 'Alice',
          email: 'alice@example.com',
          phone: '',
          countryCode: '+256',
          password: 'SecurePassword123!',
          passwordConfirmation: 'SecurePassword123!',
          preferredRole: 'buyer',
          agreedToPolicies: true,
        ),
      ).thenAnswer(
        (_) async => AuthResponse(
          message: 'Check your email',
          data: User(
            id: 1,
            name: 'Alice',
            email: 'alice@example.com',
            phone: '',
            preferredRole: 'buyer',
            status: 'pending',
            createdAt: DateTime.utc(2026),
            updatedAt: DateTime.utc(2026),
          ),
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authStateProvider.overrideWith((ref) => notifier)],
          child: const MaterialApp(home: RegisterScreen()),
        ),
      );
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Alice');
      await tester.enterText(fields.at(3), 'SecurePassword123!');
      await tester.enterText(fields.at(4), 'SecurePassword123!');
      await tester.ensureVisible(find.byType(Checkbox));
      await tester.tap(find.byType(Checkbox));
      final submit = find.widgetWithText(ElevatedButton, 'Create Account');
      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();
      expect(tester.widget<ElevatedButton>(submit).onPressed, isNull);
      expect(find.byType(EmailVerificationScreen), findsNothing);
      for (final invalidEmail in [
        'invalid',
        'alice@.example.com',
        'alice@example..com',
        '.alice@example.com',
      ]) {
        await tester.enterText(fields.at(1), invalidEmail);
        await tester.ensureVisible(submit);
        await tester.pumpAndSettle();
        expect(tester.widget<ElevatedButton>(submit).onPressed, isNull);
        expect(find.text('Please enter a valid email'), findsOneWidget);
      }
      await tester.enterText(fields.at(1), ' alice@example.com ');
      await tester.pumpAndSettle();
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      final verification = tester.widget<EmailVerificationScreen>(
        find.byType(EmailVerificationScreen),
      );
      expect(verification.identifier, 'alice@example.com');
      expect(verification.purpose, 'registration');
      expect(notifier.state.isAuthenticated, isFalse);
    },
  );
}
