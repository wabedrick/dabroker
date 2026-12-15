import 'package:broker_app/features/marketplace/models/promotion.dart';
import 'package:broker_app/features/marketplace/providers/promotion_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'promotion_fixtures.dart';

Future<void> _primeBoost(
  PropertyBoostController controller,
  PromotionTestRepository repo, {
  bool eligible = true,
}) async {
  final load = controller.loadCatalog();
  repo.catalogs.last.result.complete(promotionCatalog(eligible: eligible));
  await load;
}

Future<void> _primePackages(
  PromotionPackagesController controller,
  PromotionTestRepository repo, {
  bool sandbox = true,
}) async {
  final load = controller.load();
  repo.catalogs.last.result.complete(promotionCatalog(sandbox: sandbox));
  await load;
}

void main() {
  late PromotionTestRepository repo;
  late DateTime current;
  var keys = 0;
  setUp(() {
    repo = PromotionTestRepository();
    current = DateTime(2026, 12, 15, 12);
    keys = 0;
  });
  PropertyBoostController boost({void Function()? onReserved}) =>
      PropertyBoostController(
        repo,
        'property',
        now: () => current,
        newKey: () => 'key-${++keys}',
        onReserved: onReserved,
      );
  PromotionPackagesController packages({bool debug = true}) =>
      PromotionPackagesController(
        repo,
        'property',
        now: () => current,
        newKey: () => 'key-${++keys}',
        allowSandboxCheckout: debug,
      );

  test(
    'included retries keep the key; confirmed success refreshes once and blocks duplicates',
    () async {
      var refreshes = 0;
      final controller = boost(onReserved: () => refreshes++);
      addTearDown(controller.dispose);
      await _primeBoost(controller, repo);
      final first = controller.reserve();
      expect(await controller.reserve(), isFalse);
      expect(
        controller.chooseStart(current.add(const Duration(days: 1))),
        isFalse,
      );
      repo.reserves.single.result.completeError(
        const PromotionFailure('Offline'),
      );
      expect(await first, isFalse);
      final retry = controller.reserve();
      expect(repo.reserves.last.key, repo.reserves.first.key);
      repo.reserves.last.result.complete();
      expect(await retry, isTrue);
      expect(controller.state.reserved, isTrue);
      expect(refreshes, 1);
      expect(await controller.reserve(), isFalse);
      expect(repo.reserves, hasLength(2));
      repo.catalogs.last.result.complete(promotionCatalog());
      repo.pages.last.result.complete(promotionPage());
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.reserved, isTrue);
    },
  );

  test('only an accepted schedule change rotates the included key', () async {
    final controller = boost();
    addTearDown(controller.dispose);
    await _primeBoost(controller, repo);
    Future<String> fail() async {
      final pending = controller.reserve();
      final key = repo.reserves.last.key;
      repo.reserves.last.result.completeError(
        const PromotionFailure('Offline'),
      );
      await pending;
      return key;
    }

    final original = await fail();
    expect(
      controller.chooseStart(current.subtract(const Duration(minutes: 1))),
      isFalse,
    );
    expect(await fail(), original);
    final selected = current.add(const Duration(days: 1));
    expect(controller.chooseStart(selected), isTrue);
    final scheduled = await fail();
    expect(scheduled, isNot(original));
    expect(repo.reserves.last.start, selected);
    expect(controller.chooseStart(null), isTrue);
    expect(await fail(), isNot(scheduled));
    expect(repo.reserves.last.start, isNull);
  });

  test(
    'an uncertain scheduled reservation can resolve with the same key after its start',
    () async {
      final controller = boost();
      addTearDown(controller.dispose);
      await _primeBoost(controller, repo);
      final start = current.add(const Duration(minutes: 1));
      controller.chooseStart(start);
      final first = controller.reserve();
      repo.reserves.last.result.completeError(
        const PromotionFailure('Timeout'),
      );
      await first;
      current = start.add(const Duration(minutes: 1));
      final retry = controller.reserve();
      expect(repo.reserves.last.key, repo.reserves.first.key);
      expect(repo.reserves.last.start, start);
      repo.reserves.last.result.complete();
      await retry;
    },
  );

  test(
    'failed post-reservation reads cannot turn success into another write',
    () async {
      final controller = boost();
      addTearDown(controller.dispose);
      await _primeBoost(controller, repo);
      final pending = controller.reserve();
      repo.reserves.single.result.complete();
      await pending;
      repo.catalogs.last.result.completeError(
        const PromotionFailure('Offline'),
      );
      repo.pages.last.result.completeError(const PromotionFailure('Offline'));
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.reserved, isTrue);
      expect(await controller.reserve(), isFalse);
      final retry = controller.loadCatalog();
      repo.catalogs.last.result.complete(promotionCatalog());
      await retry;
      expect(await controller.reserve(), isFalse);
      expect(repo.reserves, hasLength(1));
    },
  );

  test(
    'ineligible properties cannot schedule or reserve included boosts',
    () async {
      final controller = boost();
      addTearDown(controller.dispose);
      await _primeBoost(controller, repo, eligible: false);
      expect(
        controller.chooseStart(current.add(const Duration(days: 1))),
        isFalse,
      );
      expect(await controller.reserve(), isFalse);
      expect(repo.reserves, isEmpty);
    },
  );

  test(
    'history deduplicates pages, suppresses duplicate loads and retries the failed page',
    () async {
      final controller = boost();
      addTearDown(controller.dispose);
      final first = controller.loadHistory();
      repo.pages.single.result.complete(promotionPage());
      await first;
      final more = controller.loadHistory(more: true);
      await controller.loadHistory(more: true);
      expect(repo.pages, hasLength(2));
      expect(repo.pages.last.page, 2);
      repo.pages.last.result.completeError(const PromotionFailure('Offline'));
      await more;
      final retry = controller.loadHistory(more: true);
      expect(repo.pages.last.page, 2);
      repo.pages.last.result.complete(promotionPage(page: 2, ids: ['a', 'b']));
      await retry;
      expect(
        controller.state.history.requireValue.items.map((item) => item.id),
        ['a', 'b'],
      );
      await controller.loadHistory(more: true);
      expect(repo.pages, hasLength(3));
    },
  );

  test(
    'refresh supersedes a slow pagination response before it can merge',
    () async {
      final controller = boost();
      addTearDown(controller.dispose);
      final initial = controller.loadHistory();
      repo.pages.last.result.complete(promotionPage());
      await initial;
      final old = controller.loadHistory(more: true);
      final refresh = controller.loadHistory();
      repo.pages.last.result.complete(promotionPage(ids: ['fresh']));
      await refresh;
      repo.pages[1].result.complete(promotionPage(page: 2, ids: ['stale']));
      await old;
      expect(controller.state.history.requireValue.items.single.id, 'fresh');
      expect(controller.state.history.requireValue.page, 1);
    },
  );

  test('new catalogue response cannot be replaced by an old failure', () async {
    final controller = boost();
    addTearDown(controller.dispose);
    final old = controller.loadCatalog();
    final fresh = controller.loadCatalog();
    repo.catalogs.last.result.complete(promotionCatalog());
    await fresh;
    repo.catalogs.first.result.completeError(
      const PromotionFailure('Old error'),
    );
    await old;
    expect(controller.canReserve, isTrue);
  });

  test(
    'disposed reservation discards success callbacks and follow-up reads',
    () async {
      var refreshes = 0;
      final controller = boost(onReserved: () => refreshes++);
      await _primeBoost(controller, repo);
      final pending = controller.reserve();
      controller.dispose();
      repo.reserves.single.result.complete();
      expect(await pending, isFalse);
      expect(refreshes, 0);
      expect(repo.catalogs, hasLength(1));
      expect(repo.pages, isEmpty);
    },
  );

  test(
    'package keys survive uncertain and confirmed outcomes for the same selection',
    () async {
      final controller = packages();
      addTearDown(controller.dispose);
      await _primePackages(controller, repo);
      final first = controller.checkout('featured');
      repo.checkouts.last.result.completeError(
        const PromotionFailure('Timeout'),
      );
      await first;
      final retry = controller.checkout('featured');
      expect(repo.checkouts.last.key, repo.checkouts.first.key);
      expect(await controller.checkout('featured'), isFalse);
      repo.checkouts.last.result.complete();
      expect(await retry, isTrue);
      expect(controller.state.busy, isTrue);
      controller.finishCheckout();
      final again = controller.checkout('featured');
      expect(repo.checkouts.last.key, repo.checkouts.first.key);
      repo.checkouts.last.result.complete();
      await again;
    },
  );

  test(
    'package start changes isolate keys and switching back recovers the original key',
    () async {
      final controller = packages();
      addTearDown(controller.dispose);
      await _primePackages(controller, repo);
      Future<String> fail() async {
        final pending = controller.checkout('featured');
        final key = repo.checkouts.last.key;
        repo.checkouts.last.result.completeError(
          const PromotionFailure('Offline'),
        );
        await pending;
        return key;
      }

      final immediate = await fail();
      final start = current.add(const Duration(days: 2));
      expect(controller.chooseStart(start), isTrue);
      final scheduled = await fail();
      expect(scheduled, isNot(immediate));
      expect(repo.checkouts.last.start, start);
      controller.chooseStart(null);
      expect(await fail(), immediate);
    },
  );

  test('invalid package schedules preserve the previous selection', () async {
    final controller = packages();
    addTearDown(controller.dispose);
    await _primePackages(controller, repo);
    final start = current.add(const Duration(days: 1));
    controller.chooseStart(start);
    expect(
      controller.chooseStart(current.subtract(const Duration(minutes: 1))),
      isFalse,
    );
    expect(
      controller.chooseStart(current.add(const Duration(days: 100))),
      isFalse,
    );
    expect(controller.state.start, start);
    final pending = controller.checkout('featured');
    expect(controller.chooseStart(null), isFalse);
    repo.checkouts.last.result.complete();
    await pending;
  });

  for (final scenario in [
    (debug: false, sandbox: true),
    (debug: true, sandbox: false),
  ]) {
    test(
      'paid package checkout stays disabled when rollout gates fail: $scenario',
      () async {
        final controller = packages(debug: scenario.debug);
        addTearDown(controller.dispose);
        await _primePackages(controller, repo, sandbox: scenario.sandbox);
        expect(await controller.checkout('featured'), isFalse);
        expect(
          controller.chooseStart(current.add(const Duration(days: 1))),
          isFalse,
        );
        expect(repo.checkouts, isEmpty);
      },
    );
  }

  test('unknown packages do not generate keys or send requests', () async {
    final controller = packages();
    addTearDown(controller.dispose);
    await _primePackages(controller, repo);
    expect(await controller.checkout('unknown'), isFalse);
    expect(keys, 0);
    expect(repo.checkouts, isEmpty);
  });

  test(
    'package catalogue failures retry while keeping the selected schedule',
    () async {
      final controller = packages();
      addTearDown(controller.dispose);
      await _primePackages(controller, repo);
      final start = current.add(const Duration(days: 1));
      controller.chooseStart(start);
      final load = controller.load();
      repo.catalogs.last.result.completeError(
        const PromotionFailure('Offline'),
      );
      await load;
      expect(controller.state.catalog.hasError, isTrue);
      final retry = controller.load();
      repo.catalogs.last.result.complete(promotionCatalog());
      await retry;
      expect(controller.state.start, start);
    },
  );

  test('disposed package checkout never returns navigation success', () async {
    final controller = packages();
    await _primePackages(controller, repo);
    final pending = controller.checkout('featured');
    controller.dispose();
    repo.checkouts.single.result.complete();
    expect(await pending, isFalse);
    controller.finishCheckout();
  });
}
