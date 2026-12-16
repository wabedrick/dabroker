import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/marketplace/models/owner_statistics.dart';
import 'package:broker_app/features/marketplace/providers/owner_statistics_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'statistics_test_support.dart';

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth() : super(AuthState());
  void account(int id) => state = AuthState(
    isAuthenticated: true,
    user: User(
      id: id,
      name: 'Owner',
      preferredRole: 'owner',
      status: 'active',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    ),
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Auth auth;
  late StatisticsTestRepository repository;
  late ProviderContainer container;
  setUp(() {
    auth = _Auth()..account(1);
    repository = StatisticsTestRepository();
    container = ProviderContainer(
      overrides: [
        authStateProvider.overrideWith((ref) => auth),
        ownerStatisticsRepositoryProvider.overrideWithValue(repository),
      ],
    );
  });
  tearDown(() => container.dispose());

  test(
    'switching accounts removes old metrics and ignores a late denial',
    () async {
      final provider = ownerStatisticsProvider((
        route: Object(),
        country: 'UG',
        organization: null,
      ));
      final listener = container.listen(provider, (_, _) {});
      addTearDown(listener.close);
      repository.requests.last.result.complete(statisticsPage(id: 'owner-a'));
      await Future<void>.delayed(Duration.zero);
      final old = container.read(provider.notifier);
      final pending = old.load(days: 7);
      auth.account(2);
      await container.pump();
      expect(old.mounted, isFalse);
      expect(container.read(provider).days, 30);
      expect(container.read(provider).result.isLoading, isTrue);
      repository.requests[1].result.completeError(
        const OwnerStatisticsFailure('Denied', statusCode: 403),
      );
      await pending;
      expect(container.read(provider).result.isLoading, isTrue);
      repository.requests.last.result.complete(statisticsPage(id: 'owner-b'));
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(provider).result.requireValue.items.single.id,
        'owner-b',
      );
    },
  );

  test('leaving a route disposes its pending loader', () async {
    final provider = ownerStatisticsProvider((
      route: Object(),
      country: 'UG',
      organization: null,
    ));
    final listener = container.listen(provider, (_, _) {});
    final old = container.read(provider.notifier);
    listener.close();
    await container.pump();
    expect(old.mounted, isFalse);
    repository.requests.single.result.complete(statisticsPage(id: 'late'));
    await Future<void>.delayed(Duration.zero);
    expect(repository.requests, hasLength(1));
  });

  test(
    'separate country and organization routes keep independent query state',
    () async {
      final a = ownerStatisticsProvider((
        route: Object(),
        country: 'UG',
        organization: null,
      ));
      final b = ownerStatisticsProvider((
        route: Object(),
        country: 'KE',
        organization: 'organization',
      ));
      final first = container.listen(a, (_, _) {});
      final second = container.listen(b, (_, _) {});
      addTearDown(first.close);
      addTearDown(second.close);
      repository.requests[0].result.complete(statisticsPage());
      repository.requests[1].result.complete(statisticsPage());
      await Future<void>.delayed(Duration.zero);
      final pending = container.read(a.notifier).load(days: 90);
      expect(repository.requests.last.scope, (
        country: 'UG',
        organization: null,
      ));
      expect(container.read(b).days, 30);
      expect(container.read(b).result.hasValue, isTrue);
      repository.requests.last.result.completeError(
        const OwnerStatisticsFailure('Offline'),
      );
      await pending;
      expect(container.read(a).result.hasError, isTrue);
      expect(container.read(b).result.hasValue, isTrue);
    },
  );
}
