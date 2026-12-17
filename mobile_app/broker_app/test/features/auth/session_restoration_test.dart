import 'package:broker_app/core/auth/auth_repository.dart';
import 'package:broker_app/core/storage/storage_service.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repository extends Mock implements AuthRepository {}

class _Storage extends Mock implements StorageService {}

void main() {
  final profile = User(
    id: 4,
    name: 'Pat',
    preferredRole: 'seller',
    status: 'active',
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  ).toJson();
  late _Storage storage;
  late _Repository repository;
  setUp(() {
    storage = _Storage();
    repository = _Repository();
    when(storage.getUser).thenReturn(profile);
  });

  Future<AuthStateNotifier> restore(String? token) async {
    when(storage.getAuthToken).thenAnswer((_) async => token);
    final auth = AuthStateNotifier(repository, storage);
    addTearDown(auth.dispose);
    await auth.sessionReady;
    return auth;
  }

  test(
    'a cached registration profile does not restore a signed-in session',
    () async {
      final auth = await restore(null);
      expect(auth.state.isAuthenticated, isFalse);
      expect(auth.state.user, isNull);
      verifyNever(storage.getUser);
    },
  );

  test('restores the owner profile when a token is present', () async {
    final auth = await restore('test-session');
    expect(auth.state.isAuthenticated, isTrue);
    expect(auth.state.user?.id, 4);
  });

  test('verifying a registration code still requires sign-in', () async {
    final auth = await restore(null);
    when(
      () => repository.verifyOtp(
        identifier: 'test@example.org',
        otp: '123456',
        purpose: 'registration',
      ),
    ).thenAnswer((_) async {});
    expect(
      await auth.verifyOtp(
        identifier: 'test@example.org',
        otp: '123456',
        purpose: 'registration',
      ),
      isTrue,
    );
    expect(auth.state.isAuthenticated, isFalse);
    expect(auth.state.isLoading, isFalse);
  });
}
