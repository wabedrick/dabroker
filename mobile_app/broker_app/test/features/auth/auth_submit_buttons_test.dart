import 'dart:async';

import 'package:broker_app/core/auth/auth_repository.dart';
import 'package:broker_app/core/storage/storage_service.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/auth/screens/login_screen.dart';
import 'package:broker_app/features/auth/screens/register_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repository extends Mock implements AuthRepository {}

class _Storage extends Mock implements StorageService {}

void main() {
  late _Repository repository;

  Future<void> open(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    repository = _Repository();
    final storage = _Storage();
    when(storage.getAuthToken).thenAnswer((_) async => null);
    final notifier = AuthStateNotifier(repository, storage);
    await notifier.sessionReady;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authStateProvider.overrideWith((ref) => notifier)],
        child: MaterialApp(home: screen),
      ),
    );
  }

  ElevatedButton button(WidgetTester tester) =>
      tester.widget<ElevatedButton>(find.byType(ElevatedButton));

  Future<void> enter(WidgetTester tester, int field, String text) async {
    await tester.enterText(find.byType(TextFormField).at(field), text);
    await tester.pumpAndSettle();
  }

  void expectReady(WidgetTester tester, bool ready) {
    final submit = button(tester);
    expect(submit.onPressed != null, ready);
    final primary = Theme.of(
      tester.element(find.byType(ElevatedButton)),
    ).colorScheme.primary;
    final background = submit.style!.backgroundColor!.resolve(
      ready ? <WidgetState>{} : {WidgetState.disabled},
    );
    expect(background == primary, ready);
  }

  Future<void> agree(WidgetTester tester) async {
    await tester.ensureVisible(find.byType(Checkbox));
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
  }

  for (final entry in <String, Widget>{
    'Welcome Back': const LoginScreen(),
    'Create Account': const RegisterScreen(),
  }.entries) {
    testWidgets('typing preserves the unrelated ${entry.key} heading', (
      tester,
    ) async {
      await open(tester, entry.value);
      final heading = find.text(entry.key).first;
      final original = tester.widget<Text>(heading);
      await enter(tester, 0, 'Profile tester');
      expect(identical(original, tester.widget<Text>(heading)), isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'registration highlights only for valid required fields and optional contact',
    (tester) async {
      await open(tester, const RegisterScreen());
      expectReady(tester, false);
      await enter(tester, 0, 'Alice');
      await enter(tester, 1, 'alice@example.com');
      await enter(tester, 3, 'short');
      await enter(tester, 4, 'short');
      expectReady(tester, false);
      await enter(tester, 3, 'SecurePassword123!');
      expectReady(tester, false);
      await enter(tester, 4, 'SecurePassword123!');
      expectReady(tester, false); // The terms are not agreed to yet.
      await agree(tester);
      expectReady(tester, true); // Phone is optional.
      await enter(tester, 0, '   ');
      expectReady(tester, false);
      await enter(tester, 0, 'Alice');
      await enter(tester, 1, 'alice@.example.com');
      expectReady(tester, false);
      await enter(tester, 1, 'alice@example.com');
      await enter(tester, 2, 'not-a-phone');
      expectReady(tester, false);
      await enter(tester, 2, '+256700000001');
      expectReady(tester, true);
      await enter(tester, 2, '');
      expectReady(tester, true);
      await enter(tester, 3, 'DifferentPassword123!');
      expectReady(tester, false);
    },
  );

  testWidgets(
    'sign in highlights when filled and stays disabled during submission',
    (tester) async {
      await open(tester, const LoginScreen());
      expectReady(tester, false);
      await enter(tester, 0, 'alice@example.com');
      expectReady(tester, false);
      await enter(
        tester,
        1,
        'password',
      ); // Existing passwords can be shorter than new registration passwords.
      expectReady(tester, true);
      await enter(tester, 0, '   ');
      expectReady(tester, false);
      await enter(tester, 0, '+256700000001');
      expectReady(tester, true);

      final pending = Completer<AuthResponse>();
      when(
        () =>
            repository.login(identifier: '+256700000001', password: 'password'),
      ).thenAnswer((_) => pending.future);
      await tester.ensureVisible(find.byType(ElevatedButton));
      await tester.tap(find.byType(ElevatedButton));
      await tester.pump();
      expectReady(tester, false);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      verify(
        () =>
            repository.login(identifier: '+256700000001', password: 'password'),
      ).called(1);
      pending.completeError('Please try again.');
      await tester.pumpAndSettle();
      expectReady(tester, true);
    },
  );

  testWidgets(
    'registration disables while submitting and restores after failure',
    (tester) async {
      await open(tester, const RegisterScreen());
      await enter(tester, 0, 'Alice');
      await enter(tester, 1, 'alice@example.com');
      await enter(tester, 3, 'SecurePassword123!');
      await enter(tester, 4, 'SecurePassword123!');
      await agree(tester);
      expectReady(tester, true);

      final pending = Completer<AuthResponse>();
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
      ).thenAnswer((_) => pending.future);
      await tester.ensureVisible(find.byType(ElevatedButton));
      await tester.tap(find.byType(ElevatedButton));
      await tester.pump();
      expectReady(tester, false);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      pending.completeError('Please try again.');
      await tester.pumpAndSettle();
      expectReady(tester, true);
      verify(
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
      ).called(1);
    },
  );
}
