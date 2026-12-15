import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/marketplace/models/promotion.dart';
import 'package:broker_app/features/marketplace/providers/promotion_providers.dart';
import 'package:broker_app/features/properties/models/property_query_params.dart';
import 'package:broker_app/features/properties/providers/property_list_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'promotion_fixtures.dart';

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

class _Properties extends StateNotifier<PropertyListState>
    implements PropertyListNotifier {
  _Properties() : super(const PropertyListState());
  int refreshes = 0;
  @override
  Future<void> refresh({PropertyQueryParams? params}) async {
    refreshes++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Auth auth;
  late _Properties properties;
  late PromotionTestRepository repo;
  late ProviderContainer container;
  setUp(() {
    auth = _Auth()..account(1);
    properties = _Properties();
    repo = PromotionTestRepository();
    container = ProviderContainer(
      overrides: [
        authStateProvider.overrideWith((ref) => auth),
        propertyListProvider.overrideWith((ref) => properties),
        promotionRepositoryProvider.overrideWithValue(repo),
      ],
    );
  });
  tearDown(() => container.dispose());

  test(
    'logout during reservation prevents previous-account refreshes and success',
    () async {
      container.read(propertyListProvider);
      final provider = propertyBoostProvider((
        route: Object(),
        propertyId: 'property',
      ));
      final listener = container.listen(provider, (_, _) {});
      addTearDown(listener.close);
      repo.catalogs.single.result.complete(promotionCatalog());
      repo.pages.single.result.complete(promotionPage());
      await Future<void>.delayed(Duration.zero);
      final old = container.read(provider.notifier);
      final pending = old.reserve();
      auth.account(null);
      await container.pump();
      expect(old.mounted, isFalse);
      repo.reserves.single.result.complete();
      expect(await pending, isFalse);
      expect(properties.refreshes, 0);
      expect(container.read(provider).catalog.isLoading, isTrue);
    },
  );

  test(
    'successful reservation refreshes a cached feed once without eagerly creating one',
    () async {
      final provider = propertyBoostProvider((
        route: Object(),
        propertyId: 'property',
      ));
      final listener = container.listen(provider, (_, _) {});
      addTearDown(listener.close);
      repo.catalogs.single.result.complete(promotionCatalog());
      repo.pages.single.result.complete(promotionPage());
      await Future<void>.delayed(Duration.zero);
      expect(container.exists(propertyListProvider), isFalse);
      container.read(propertyListProvider);
      final pending = container.read(provider.notifier).reserve();
      repo.reserves.single.result.complete();
      await pending;
      expect(properties.refreshes, 1);
      expect(await container.read(provider.notifier).reserve(), isFalse);
      expect(properties.refreshes, 1);
    },
  );

  test(
    'package controllers isolate properties and discard replies after account changes',
    () async {
      final a = promotionPackagesProvider((route: Object(), propertyId: 'a'));
      final b = promotionPackagesProvider((route: Object(), propertyId: 'b'));
      final first = container.listen(a, (_, _) {});
      final second = container.listen(b, (_, _) {});
      addTearDown(first.close);
      addTearDown(second.close);
      for (final catalog in repo.catalogs) {
        catalog.result.complete(promotionCatalog());
      }
      await Future<void>.delayed(Duration.zero);
      final old = container.read(a.notifier);
      final pending = old.checkout('featured');
      expect(repo.checkouts.single.property, 'a');
      expect(container.read(b).busy, isFalse);
      auth.account(2);
      await container.pump();
      expect(old.mounted, isFalse);
      repo.checkouts.single.result.complete();
      expect(await pending, isFalse);
      expect(container.read(a).catalog.isLoading, isTrue);
      expect(container.read(b).catalog.isLoading, isTrue);
    },
  );

  test(
    'leaving the boost route disposes both loaders and ignores late failures',
    () async {
      final provider = propertyBoostProvider((
        route: Object(),
        propertyId: 'property',
      ));
      final listener = container.listen(provider, (_, _) {});
      final old = container.read(provider.notifier);
      listener.close();
      await container.pump();
      expect(old.mounted, isFalse);
      repo.catalogs.single.result.completeError(
        const PromotionFailure('Offline'),
      );
      repo.pages.single.result.completeError(const PromotionFailure('Offline'));
      await Future<void>.delayed(Duration.zero);
      expect(properties.refreshes, 0);
    },
  );
}
