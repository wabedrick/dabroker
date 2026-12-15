import 'package:broker_app/features/marketplace/models/marketplace_catalog.dart';
import 'package:broker_app/features/marketplace/providers/catalog_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'catalog_fixtures.dart';

Future<void> prime(
  CatalogController controller,
  CatalogTestRepository repo, {
  MarketplaceCatalog? catalog,
}) async {
  final pending = controller.load();
  repo.markets.last.complete(testMarkets);
  await Future<void>.delayed(Duration.zero);
  repo.catalogs.last.result.complete(catalog ?? testCatalog());
  await pending;
}

void main() {
  late CatalogTestRepository repo;
  late CatalogController controller;
  var keys = 0;
  setUp(() {
    repo = CatalogTestRepository();
    keys = 0;
    controller = CatalogController(
      repo,
      allowSandboxCheckout: true,
      newKey: () => 'key-${++keys}',
    );
  });
  tearDown(() {
    if (controller.mounted) controller.dispose();
  });

  test(
    'invalid initial market falls back to the first active country',
    () async {
      controller.dispose();
      controller = CatalogController(
        repo,
        initialCountry: 'XX',
        allowSandboxCheckout: true,
        newKey: () => 'key',
      );
      await prime(controller, repo);
      expect(repo.catalogs.single.country, 'UG');
      expect(controller.state.country, 'UG');
      expect(() => controller.state.markets.clear(), throwsUnsupportedError);
      await controller.load(country: 'XX');
      expect(repo.catalogs, hasLength(1));
    },
  );

  test(
    'no active markets makes no invalid catalogue request or financial command',
    () async {
      final pending = controller.load();
      repo.markets.single.complete([]);
      await pending;
      expect(repo.catalogs, isEmpty);
      expect(controller.state.country, isNull);
      expect(controller.state.result.requireValue.offers, isEmpty);
      expect(
        await controller.checkout('owner-plus', SubscriptionInterval.monthly),
        isFalse,
      );
      expect(await controller.startTrial('owner-plus'), isFalse);
    },
  );

  test(
    'failed countries can retry; a failed catalogue retains validated markets',
    () async {
      final failed = controller.load();
      repo.markets.single.completeError(const CatalogFailure('Offline'));
      await failed;
      expect(controller.state.result.hasError, isTrue);
      final retry = controller.load();
      repo.markets.last.complete(testMarkets);
      await Future<void>.delayed(Duration.zero);
      repo.catalogs.last.result.completeError(const CatalogFailure('Offline'));
      await retry;
      final last = controller.load();
      repo.catalogs.last.result.complete(testCatalog());
      await last;
      expect(repo.markets, hasLength(2));
      expect(controller.state.result.hasValue, isTrue);
    },
  );

  test('a late old-market response cannot replace a newer selection', () async {
    await prime(controller, repo);
    final old = controller.load(country: 'KE');
    final latest = controller.load(country: 'UG');
    repo.catalogs.last.result.complete(testCatalog(free: true));
    await latest;
    repo.catalogs[1].result.completeError(const CatalogFailure('Old failure'));
    await old;
    expect(controller.state.country, 'UG');
    expect(
      controller.state.result.requireValue.offers.single.price,
      BigInt.zero,
    );
  });

  test(
    'uncertain checkout retries reuse the key until a confirmed success',
    () async {
      await prime(controller, repo);
      final first = controller.checkout(
        'owner-plus',
        SubscriptionInterval.monthly,
      );
      expect(
        await controller.checkout('owner-plus', SubscriptionInterval.monthly),
        isFalse,
      );
      repo.checkouts.single.result.completeError(
        const CatalogFailure('Timed out'),
      );
      expect(await first, isFalse);
      expect(controller.state.commandError, 'Timed out');
      final retry = controller.checkout(
        'owner-plus',
        SubscriptionInterval.monthly,
      );
      expect(repo.checkouts.last.key, repo.checkouts.first.key);
      expect(keys, 1);
      repo.checkouts.last.result.complete();
      expect(await retry, isTrue);
      expect(controller.state.busy, isTrue);
      expect(
        await controller.checkout('owner-plus', SubscriptionInterval.monthly),
        isFalse,
      );
      controller.finishCommand();
      final next = controller.checkout(
        'owner-plus',
        SubscriptionInterval.monthly,
      );
      expect(repo.checkouts.last.key, 'key-2');
      repo.checkouts.last.result.complete();
      await next;
    },
  );

  test(
    'keys distinguish interval, country and organization and survive switching back',
    () async {
      await prime(controller, repo);
      Future<String> fail(SubscriptionInterval interval) async {
        final pending = controller.checkout('owner-plus', interval);
        final request = repo.checkouts.last;
        request.result.completeError(const CatalogFailure('Offline'));
        await pending;
        return request.key;
      }

      final personal = await fail(SubscriptionInterval.monthly);
      final annual = await fail(SubscriptionInterval.annual);
      controller.chooseAccount((id: 'org', name: 'Owners'));
      final organization = await fail(SubscriptionInterval.monthly);
      expect(repo.checkouts.last.scope.organization, 'org');
      controller.chooseAccount(null);
      final change = controller.load(country: 'KE');
      repo.catalogs.last.result.complete(testCatalog());
      await change;
      final kenya = await fail(SubscriptionInterval.monthly);
      final back = controller.load(country: 'UG');
      repo.catalogs.last.result.complete(testCatalog());
      await back;
      expect(await fail(SubscriptionInterval.monthly), personal);
      expect({personal, annual, organization, kenya}, hasLength(4));
    },
  );

  test(
    'billing scope is locked during a command and its result route',
    () async {
      await prime(controller, repo);
      final pending = controller.checkout(
        'owner-plus',
        SubscriptionInterval.monthly,
      );
      controller.chooseAccount((id: 'other', name: 'Other'));
      await controller.load(country: 'KE');
      expect(controller.state.organization, isNull);
      expect(controller.state.country, 'UG');
      expect(repo.catalogs, hasLength(1));
      expect(repo.checkouts.single.scope.country, 'UG');
      repo.checkouts.single.result.complete();
      await pending;
      controller.chooseAccount((id: 'other', name: 'Other'));
      expect(controller.state.organization, isNull);
      controller.finishCommand();
      controller.chooseAccount((id: 'other', name: 'Other'));
      expect(controller.state.organization!.id, 'other');
    },
  );

  for (final scenario in [
    (
      debug: false,
      sandbox: true,
      purchases: true,
      free: false,
      kind: 'owner_plan',
    ),
    (
      debug: true,
      sandbox: false,
      purchases: true,
      free: false,
      kind: 'owner_plan',
    ),
    (
      debug: true,
      sandbox: true,
      purchases: false,
      free: false,
      kind: 'owner_plan',
    ),
    (
      debug: true,
      sandbox: true,
      purchases: true,
      free: true,
      kind: 'owner_plan',
    ),
    (
      debug: true,
      sandbox: true,
      purchases: true,
      free: false,
      kind: 'professional_plan',
    ),
  ]) {
    test(
      'checkout is rejected before HTTP when ineligible: $scenario',
      () async {
        controller.dispose();
        controller = CatalogController(
          repo,
          allowSandboxCheckout: scenario.debug,
          newKey: () => 'key',
        );
        await prime(
          controller,
          repo,
          catalog: testCatalog(
            sandbox: scenario.sandbox,
            purchases: scenario.purchases,
            free: scenario.free,
            kind: scenario.kind,
          ),
        );
        expect(
          await controller.checkout('owner-plus', SubscriptionInterval.monthly),
          isFalse,
        );
        expect(repo.checkouts, isEmpty);
      },
    );
  }

  test(
    'missing annual pricing and unknown plan IDs never send checkout requests',
    () async {
      await prime(controller, repo, catalog: testCatalog(annual: false));
      expect(
        await controller.checkout('owner-plus', SubscriptionInterval.annual),
        isFalse,
      );
      expect(
        await controller.checkout('unknown', SubscriptionInterval.monthly),
        isFalse,
      );
      expect(repo.checkouts, isEmpty);
    },
  );

  test(
    'free trials stay personal, single-flight and available without paid sandbox checkout',
    () async {
      controller.dispose();
      controller = CatalogController(
        repo,
        allowSandboxCheckout: false,
        newKey: () => 'key',
      );
      await prime(controller, repo, catalog: testCatalog(sandbox: false));
      controller.chooseAccount((id: 'org', name: 'Owners'));
      expect(await controller.startTrial('owner-plus'), isFalse);
      controller.chooseAccount(null);
      final pending = controller.startTrial('owner-plus');
      expect(await controller.startTrial('owner-plus'), isFalse);
      expect(repo.trials.single.country, 'UG');
      repo.trials.single.result.complete();
      expect(await pending, isTrue);
      expect(controller.state.busy, isTrue);
      controller.finishCommand();
      expect(controller.state.busy, isFalse);
    },
  );

  test(
    'failed trials keep the catalogue and provide safe manual retry feedback',
    () async {
      await prime(controller, repo);
      final pending = controller.startTrial('owner-plus');
      repo.trials.single.result.completeError(
        StateError('private diagnostics'),
      );
      expect(await pending, isFalse);
      expect(controller.state.commandError, 'Could not start trial. Retry.');
      expect(controller.state.result.hasValue, isTrue);
      final retry = controller.startTrial('owner-plus');
      repo.trials.last.result.complete();
      expect(await retry, isTrue);
    },
  );

  test(
    'disposed checkout never publishes success or mutates a new account',
    () async {
      await prime(controller, repo);
      final pending = controller.checkout(
        'owner-plus',
        SubscriptionInterval.monthly,
      );
      controller.dispose();
      repo.checkouts.single.result.complete();
      expect(await pending, isFalse);
      controller.finishCommand();
    },
  );

  test('disposed loading ignores late catalogues', () async {
    final pending = controller.load();
    controller.dispose();
    repo.markets.single.complete(testMarkets);
    await pending;
    expect(repo.catalogs, isEmpty);
  });
}
