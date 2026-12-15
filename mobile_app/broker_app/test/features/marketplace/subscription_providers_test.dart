import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/marketplace/models/subscription.dart';
import 'package:broker_app/features/marketplace/providers/subscription_providers.dart';
import 'package:broker_app/features/properties/providers/property_list_provider.dart';
import 'package:broker_app/features/properties/models/property_query_params.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'subscription_fixtures.dart';
import 'subscription_test_repository.dart';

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
  late SubscriptionTestRepository repo;
  late ProviderContainer container;
  setUp(() {
    auth = _Auth()..account(1);
    properties = _Properties();
    repo = SubscriptionTestRepository();
    container = ProviderContainer(
      overrides: [
        authStateProvider.overrideWith((ref) => auth),
        subscriptionRepositoryProvider.overrideWithValue(repo),
        propertyListProvider.overrideWith((ref) => properties),
      ],
    );
  });
  tearDown(() => container.dispose());

  test(
    'account changes replace both controllers and discard old results',
    () async {
      final subscriptions = subscriptionsProvider((
        route: Object(),
        country: 'UG',
        organization: null,
      ));
      final selection = listingSelectionProvider((
        route: Object(),
        country: 'UG',
        organization: null,
      ));
      final a = container.listen(subscriptions, (_, _) {});
      final b = container.listen(selection, (_, _) {});
      addTearDown(a.close);
      addTearDown(b.close);
      final oldSubscriptions = container.read(subscriptions.notifier);
      final oldSelection = container.read(selection.notifier);
      auth.account(2);
      await container.pump();
      expect(oldSubscriptions.mounted, isFalse);
      expect(oldSelection.mounted, isFalse);
      expect(
        container.read(subscriptions.notifier),
        isNot(same(oldSubscriptions)),
      );
      repo.overviews.first.result.complete(
        subscriptionOverview(id: 'old-plan'),
      );
      repo.pages.first.result.complete(
        SubscriptionHistoryPage(entries: [], lastPage: 9),
      );
      repo.options.first.result.complete(subscriptionOptions());
      await Future<void>.delayed(Duration.zero);
      expect(container.read(subscriptions).result.isLoading, isTrue);
      expect(container.read(selection).result.isLoading, isTrue);
      expect(container.exists(propertyListProvider), isFalse);
    },
  );

  test('plan loading does not eagerly create a property feed', () async {
    final provider = subscriptionsProvider((
      route: Object(),
      country: 'UG',
      organization: null,
    ));
    final listener = container.listen(provider, (_, _) {});
    addTearDown(listener.close);
    repo.overviews.single.result.complete(subscriptionOverview());
    repo.pages.single.result.complete(
      SubscriptionHistoryPage(entries: [], lastPage: 1),
    );
    await Future<void>.delayed(Duration.zero);
    expect(container.read(provider).result.hasValue, isTrue);
    expect(container.exists(propertyListProvider), isFalse);
    listener.close();
    final old = container.read(provider.notifier);
    await container.pump();
    expect(old.mounted, isFalse);
  });

  test(
    'successful listing selection refreshes an existing feed exactly once',
    () async {
      container.read(propertyListProvider);
      final provider = listingSelectionProvider((
        route: Object(),
        country: 'UG',
        organization: 'org',
      ));
      final listener = container.listen(provider, (_, _) {});
      addTearDown(listener.close);
      repo.options.single.result.complete(subscriptionOptions());
      await Future<void>.delayed(Duration.zero);
      final controller = container.read(provider.notifier);
      final failed = controller.save();
      repo.selections.single.result.completeError(
        const SubscriptionFailure('Offline'),
      );
      await failed;
      expect(properties.refreshes, 0);
      final saved = controller.save();
      repo.selections.last.result.complete();
      expect(await saved, isTrue);
      expect(properties.refreshes, 1);
      expect(await controller.save(), isFalse);
      expect(properties.refreshes, 1);
    },
  );

  test(
    'logout during selection save prevents old-account success callbacks',
    () async {
      container.read(propertyListProvider);
      final provider = listingSelectionProvider((
        route: Object(),
        country: 'UG',
        organization: null,
      ));
      final listener = container.listen(provider, (_, _) {});
      addTearDown(listener.close);
      repo.options.single.result.complete(subscriptionOptions());
      await Future<void>.delayed(Duration.zero);
      final old = container.read(provider.notifier);
      final pending = old.save();
      auth.account(null);
      await container.pump();
      repo.selections.single.result.complete();
      expect(await pending, isFalse);
      expect(properties.refreshes, 0);
    },
  );
}
