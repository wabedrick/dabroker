import 'package:broker_app/core/auth/auth_repository.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/storage/storage_service.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/profile/screens/edit_profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _AuthRepository extends Mock implements AuthRepository {}

class _Storage extends Mock implements StorageService {}

void main() {
  final user = User(
    id: 1,
    name: 'Pat',
    preferredRole: 'buyer',
    status: 'active',
    createdAt: DateTime.utc(2025),
    updatedAt: DateTime.utc(2025),
  );
  late _AuthRepository repository;

  Future<void> openEditor(WidgetTester tester, User profile) async {
    repository = _AuthRepository();
    final storage = _Storage();
    when(storage.getAuthToken).thenAnswer((_) async => null);
    when(
      () => repository.updateProfile(any()),
    ).thenAnswer((_) async => profile);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(repository),
          storageServiceProvider.overrideWithValue(storage),
        ],
        child: MaterialApp(home: EditProfileScreen(user: profile)),
      ),
    );
  }

  Future<void> save(WidgetTester tester) async {
    final button = find.text('Save Changes');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('can change a name with a missing email and a legacy phone', (
    tester,
  ) async {
    await openEditor(tester, user.copyWith(phone: '0700 000 000'));
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Full Name'),
      'Pat K',
    );
    await save(tester);
    final payload =
        verify(() => repository.updateProfile(captureAny())).captured.single
            as Map;
    expect(payload['name'], 'Pat K');
    expect(payload.containsKey('email'), isFalse);
    expect(payload.containsKey('phone'), isFalse);
  });

  testWidgets('rejects a malformed new phone and submits a corrected number', (
    tester,
  ) async {
    await openEditor(tester, user.copyWith(email: 'pat@example.org'));
    final phone = find.widgetWithText(TextFormField, 'Phone Number');
    await tester.enterText(phone, 'not a number');
    await save(tester);
    verifyNever(() => repository.updateProfile(any()));
    await tester.ensureVisible(phone);
    await tester.enterText(phone, '+256700000099');
    await save(tester);
    final payload =
        verify(() => repository.updateProfile(captureAny())).captured.single
            as Map;
    expect(payload['phone'], '+256700000099');
    expect(payload.containsKey('email'), isFalse);
  });

  testWidgets('a super admin can change email with no phone on file', (
    tester,
  ) async {
    await openEditor(tester, user.copyWith(roles: ['super_admin']));
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email Address'),
      'pat@example.org',
    );
    await save(tester);
    final payload =
        verify(() => repository.updateProfile(captureAny())).captured.single
            as Map;
    expect(payload['email'], 'pat@example.org');
    expect(payload.containsKey('phone'), isFalse);
  });
}
