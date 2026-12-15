import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/marketplace/models/marketplace_catalog.dart';
import 'package:broker_app/features/marketplace/providers/catalog_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'catalog_fixtures.dart';

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth() : super(AuthState());
  void account(int? id) => state = AuthState(
    isAuthenticated: id != null,
    user: id == null
        ? null
        : User(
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
  late CatalogTestRepository repo;
  late ProviderContainer container;
  setUp(() {
    auth = _Auth()..account(1);
    repo = CatalogTestRepository();
    container = ProviderContainer(
      overrides: [
        authStateProvider.overrideWith((ref) => auth),
        catalogRepositoryProvider.overrideWithValue(repo),
      ],
    );
  });
  tearDown(() => container.dispose());

  test(
    'account replacement discards old checkout replies and retry keys',
    () async {
      final provider = catalogProvider((
        route: Object(),
        country: 'UG',
        organization: null,
      ));
      final listener = container.listen(provider, (_, _) {});
      addTearDown(listener.close);
      repo.markets.single.complete(testMarkets);
      await Future<void>.delayed(Duration.zero);
      repo.catalogs.single.result.complete(testCatalog());
      await Future<void>.delayed(Duration.zero);
      final old = container.read(provider.notifier);
      final pending = old.checkout('owner-plus', SubscriptionInterval.monthly);
      final oldKey = repo.checkouts.single.key;
      auth.account(2);
      await container.pump();
      expect(old.mounted, isFalse);
      repo.checkouts.single.result.complete();
      expect(await pending, isFalse);
      repo.markets.last.complete(testMarkets);
      await Future<void>.delayed(Duration.zero);
      repo.catalogs.last.result.complete(testCatalog());
      await Future<void>.delayed(Duration.zero);
      final current = container.read(provider.notifier);
      final next = current.checkout('owner-plus', SubscriptionInterval.monthly);
      expect(repo.checkouts.last.key, isNot(oldKey));
      repo.checkouts.last.result.complete();
      await next;
      current.finishCommand();
      expect(container.read(provider).busy, isFalse);
    },
  );

  test('leaving a route releases pending catalogue work', () async {
    final provider = catalogProvider((
      route: Object(),
      country: 'UG',
      organization: null,
    ));
    final listener = container.listen(provider, (_, _) {});
    final old = container.read(provider.notifier);
    listener.close();
    await container.pump();
    expect(old.mounted, isFalse);
    repo.markets.single.complete(testMarkets);
    await Future<void>.delayed(Duration.zero);
    expect(repo.catalogs, isEmpty);
  });

  test(
    'independent routes retain independent market selection and retry state',
    () async {
      final a = catalogProvider((
        route: Object(),
        country: 'UG',
        organization: null,
      ));
      final b = catalogProvider((
        route: Object(),
        country: 'KE',
        organization: null,
      ));
      final first = container.listen(a, (_, _) {});
      final second = container.listen(b, (_, _) {});
      addTearDown(first.close);
      addTearDown(second.close);
      for (final market in repo.markets) {
        market.complete(testMarkets);
      }
      await Future<void>.delayed(Duration.zero);
      for (final catalog in repo.catalogs) {
        catalog.result.complete(testCatalog());
      }
      await Future<void>.delayed(Duration.zero);
      final pending = container
          .read(a.notifier)
          .checkout('owner-plus', SubscriptionInterval.monthly);
      expect(container.read(a).busy, isTrue);
      expect(container.read(b).busy, isFalse);
      expect(container.read(b).country, 'KE');
      repo.checkouts.single.result.completeError(
        const CatalogFailure('Offline'),
      );
      await pending;
      expect(container.read(a).commandError, 'Offline');
      expect(container.read(b).commandError, isNull);
    },
  );
}
