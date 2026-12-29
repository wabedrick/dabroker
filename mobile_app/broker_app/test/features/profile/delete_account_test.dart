import 'dart:async';

import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/auth/auth_repository.dart';
import 'package:broker_app/core/errors/request_failure.dart';
import 'package:broker_app/core/storage/storage_service.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/profile/screens/delete_account_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repository extends Mock implements AuthRepository {}

class _Storage extends Mock implements StorageService {}

void main() {
  late _Repository repository;
  late AuthStateNotifier auth;
  setUp(() async {
    repository = _Repository();
    final storage = _Storage();
    when(storage.getAuthToken).thenAnswer((_) async => 'token');
    when(storage.getUser).thenReturn(
      User(
        id: 1,
        name: 'Pat',
        preferredRole: 'buyer',
        status: 'active',
        createdAt: DateTime.utc(2025),
        updatedAt: DateTime.utc(2025),
      ).toJson(),
    );
    auth = AuthStateNotifier(repository, storage);
    await auth.sessionReady;
  });

  Future<void> open(
    WidgetTester tester, {
    List<String> blockers = const [],
  }) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    when(repository.accountDeletionStatus).thenAnswer(
      (_) async =>
          (canDelete: blockers.isEmpty, blockers: blockers, retentionYears: 5),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(repository),
          authStateProvider.overrideWith((ref) => auth),
        ],
        child: MaterialApp.router(
          routerConfig: GoRouter(
            routes: [
              GoRoute(
                path: '/',
                builder: (_, _) => const DeleteAccountScreen(),
              ),
              GoRoute(
                path: AppRoutes.welcome,
                builder: (_, _) => const Scaffold(body: Text('Welcome page')),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder deleteButton() => find.byType(FilledButton);
  bool ready(WidgetTester tester) =>
      tester.widget<FilledButton>(deleteButton()).onPressed != null;

  Future<void> confirm(WidgetTester tester) async {
    await tester.tap(deleteButton());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pump();
  }

  Future<void> fill(WidgetTester tester) async {
    await tester.tap(find.byType(Checkbox));
    await tester.enterText(find.byType(TextField), 'secret-password');
    await tester.pump();
  }

  testWidgets('needs understanding, a password and a final yes', (
    tester,
  ) async {
    await open(tester);
    expect(find.textContaining('for 5 years'), findsOneWidget);
    expect(ready(tester), isFalse);
    await tester.enterText(find.byType(TextField), 'secret-password');
    await tester.pump();
    expect(ready(tester), isFalse);
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(ready(tester), isTrue);
    await tester.tap(deleteButton());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep my account'));
    await tester.pumpAndSettle();
    verifyNever(() => repository.deleteAccount(any()));
  });

  testWidgets('deletes once, signs out and returns to the start', (
    tester,
  ) async {
    final pending = Completer<void>();
    when(
      () => repository.deleteAccount('secret-password'),
    ).thenAnswer((_) => pending.future);
    await open(tester);
    await fill(tester);
    await confirm(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(ready(tester), isFalse);
    expect(auth.state.isAuthenticated, isTrue);
    pending.complete();
    await tester.pumpAndSettle();
    verify(() => repository.deleteAccount('secret-password')).called(1);
    expect(auth.state.isAuthenticated, isFalse);
    expect(auth.state.user, isNull);
    expect(find.text('Welcome page'), findsOneWidget);
    expect(find.text('Your account has been deleted.'), findsOneWidget);
  });

  testWidgets('a wrong password keeps the account and says so', (tester) async {
    when(() => repository.deleteAccount(any())).thenThrow(
      const RequestFailure(
        'Invalid.',
        statusCode: 422,
        fieldErrors: {
          'password': ['That password is not right.'],
        },
      ),
    );
    await open(tester);
    await fill(tester);
    await confirm(tester);
    await tester.pumpAndSettle();
    expect(find.text('That password is not right.'), findsOneWidget);
    expect(auth.state.isAuthenticated, isTrue);
    expect(ready(tester), isTrue);
  });

  testWidgets('says what must be settled first', (tester) async {
    await open(tester, blockers: const ['You have a paid stay coming up.']);
    expect(
      find.textContaining('You have a paid stay coming up.'),
      findsOneWidget,
    );
    expect(deleteButton(), findsNothing);
  });

  test('erasing the phone leaves nothing personal', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    FlutterSecureStorage.setMockInitialValues({
      'auth_token': 'token',
      'trusted_device_token': 'trusted',
    });
    SharedPreferences.setMockInitialValues({
      'user': '{"name":"Pat"}',
      'recent_searches': ['Kololo'],
    });
    final preferences = await SharedPreferences.getInstance();
    await StorageService(preferences).eraseEverything();
    expect(preferences.getKeys(), isEmpty);
    expect(await const FlutterSecureStorage().readAll(), isEmpty);
  });
}
