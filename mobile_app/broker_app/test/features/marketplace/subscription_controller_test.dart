import 'package:broker_app/features/marketplace/models/subscription.dart';
import 'package:broker_app/features/marketplace/providers/subscription_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'subscription_fixtures.dart';
import 'subscription_test_repository.dart';

void completeSnapshot(
  SubscriptionTestRepository repo,
  int index, {
  String? id = 'subscription',
  List<SubscriptionHistoryEntry>? entries,
}) {
  repo.overviews[index].result.complete(subscriptionOverview(id: id));
  repo.pages[index].result.complete(
    SubscriptionHistoryPage(
      entries: entries ?? [subscriptionEntry()],
      lastPage: 3,
    ),
  );
}

void main() {
  test(
    'switching organization resets pages and discards old results and effects',
    () async {
      final repo = SubscriptionTestRepository();
      var changes = 0;
      final controller = SubscriptionsController(
        repo,
        country: 'UG',
        onPlanChanged: () => changes++,
      );
      addTearDown(controller.dispose);
      final old = controller.load(page: 2);
      final latest = controller.chooseAccount((id: 'org', name: 'Owners'));
      expect(repo.pages.last.page, 1);
      expect(repo.overviews.last.scope, (country: 'UG', organization: 'org'));
      completeSnapshot(repo, 1, id: 'organization-plan');
      await latest;
      completeSnapshot(repo, 0, id: 'personal-plan');
      await old;
      expect(controller.state.organization!.id, 'org');
      expect(
        controller.state.result.requireValue.overview.plan!.id,
        'organization-plan',
      );
      expect(changes, 1);
      final personal = controller.chooseAccount(null);
      expect(repo.pages.last.scope.organization, isNull);
      expect(repo.pages.last.page, 1);
      completeSnapshot(repo, 2);
      await personal;
    },
  );

  test(
    'plan changes refresh results once; pages and unchanged plans do not',
    () async {
      final repo = SubscriptionTestRepository();
      var changes = 0;
      final controller = SubscriptionsController(
        repo,
        country: 'UG',
        onPlanChanged: () => changes++,
      );
      addTearDown(controller.dispose);
      for (final id in [null, 'plan', 'plan', null]) {
        final pending = controller.load();
        completeSnapshot(repo, repo.pages.length - 1, id: id);
        await pending;
      }
      expect(changes, 2);
    },
  );

  test(
    'failed page retains scope for retry and cannot invent a free plan',
    () async {
      final repo = SubscriptionTestRepository();
      final controller = SubscriptionsController(
        repo,
        country: 'KE',
        organization: (id: 'org', name: 'Owners'),
      );
      addTearDown(controller.dispose);
      final failed = controller.load(page: 2);
      repo.overviews.single.result.completeError(
        const SubscriptionFailure('Offline'),
      );
      repo.pages.single.result.complete(
        SubscriptionHistoryPage(entries: [], lastPage: 3),
      );
      await failed;
      expect(controller.state.result.hasError, isTrue);
      final retry = controller.load();
      expect(repo.pages.last.page, 2);
      expect(repo.pages.last.scope, (country: 'KE', organization: 'org'));
      completeSnapshot(repo, 1);
      await retry;
      expect(controller.state.result.hasValue, isTrue);
    },
  );

  test('an old failure cannot replace a newer successful page', () async {
    final repo = SubscriptionTestRepository();
    final controller = SubscriptionsController(repo, country: 'UG');
    addTearDown(controller.dispose);
    final old = controller.load();
    final current = controller.load(page: 2);
    completeSnapshot(repo, 1);
    await current;
    repo.overviews[0].result.completeError(
      const SubscriptionFailure('Offline'),
    );
    repo.pages[0].result.completeError(const SubscriptionFailure('Offline'));
    await old;
    expect(controller.state.page, 2);
    expect(controller.state.result.hasValue, isTrue);
  });

  for (final entry in [
    subscriptionEntry(canCancel: false),
    subscriptionEntry(status: 'grace'),
    subscriptionEntry(cancelledAt: DateTime.utc(2026, 12, 10)),
  ]) {
    test(
      'an ineligible subscription cannot be cancelled: ${entry.status}/${entry.canCancel}/${entry.cancelledAt}',
      () async {
        final repo = SubscriptionTestRepository();
        final controller = SubscriptionsController(repo, country: 'UG');
        addTearDown(controller.dispose);
        final pending = controller.load();
        completeSnapshot(repo, 0, entries: [entry]);
        await pending;
        expect(await controller.cancel(entry.id), isFalse);
        expect(await controller.cancel('not-in-history'), isFalse);
        expect(repo.cancellations, isEmpty);
      },
    );
  }

  test(
    'cancellation is single-flight and preserves access until the server end date',
    () async {
      final repo = SubscriptionTestRepository();
      final controller = SubscriptionsController(repo, country: 'UG');
      addTearDown(controller.dispose);
      final load = controller.load();
      completeSnapshot(repo, 0);
      await load;
      final pending = controller.cancel('subscription');
      expect(await controller.cancel('subscription'), isFalse);
      await controller.chooseAccount((id: 'other', name: 'Other'));
      await controller.load(page: 2);
      expect(controller.state.organization, isNull);
      expect(repo.pages, hasLength(1));
      expect(repo.cancellations, hasLength(1));
      expect(
        controller.state.result.requireValue.overview.plan!.accessUntil,
        DateTime.utc(2026, 12, 23),
      );
      repo.cancellations.single.result.complete();
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.busy, isTrue);
      completeSnapshot(
        repo,
        1,
        entries: [subscriptionEntry(cancelledAt: DateTime.utc(2026, 12, 10))],
      );
      expect(await pending, isTrue);
      expect(controller.canCancel('subscription'), isFalse);
      expect(
        controller.state.result.requireValue.overview.plan!.accessUntil,
        DateTime.utc(2026, 12, 23),
      );
    },
  );

  test(
    'failed cancellation keeps previous entitlements and safe retry feedback',
    () async {
      final repo = SubscriptionTestRepository();
      final controller = SubscriptionsController(repo, country: 'UG');
      addTearDown(controller.dispose);
      final load = controller.load();
      completeSnapshot(repo, 0);
      await load;
      final previous = controller.state.result.requireValue;
      final cancel = controller.cancel('subscription');
      repo.cancellations.single.result.completeError(
        const SubscriptionFailure('Awaiting payment confirmation.'),
      );
      expect(await cancel, isFalse);
      expect(controller.state.result.requireValue, same(previous));
      expect(controller.state.commandError, 'Awaiting payment confirmation.');
      final retry = controller.cancel('subscription');
      expect(controller.state.commandError, isNull);
      repo.cancellations.last.result.completeError(
        StateError('private diagnostics'),
      );
      await retry;
      expect(controller.state.commandError, 'Could not cancel. Retry.');
    },
  );

  test(
    'failed refresh after cancellation requires a read retry, not another write',
    () async {
      final repo = SubscriptionTestRepository();
      final controller = SubscriptionsController(repo, country: 'UG');
      addTearDown(controller.dispose);
      final load = controller.load();
      completeSnapshot(repo, 0);
      await load;
      final cancel = controller.cancel('subscription');
      repo.cancellations.single.result.complete();
      await Future<void>.delayed(Duration.zero);
      repo.overviews.last.result.completeError(
        const SubscriptionFailure('Offline'),
      );
      repo.pages.last.result.complete(
        SubscriptionHistoryPage(entries: [], lastPage: 1),
      );
      await cancel;
      expect(controller.state.result.hasError, isTrue);
      expect(await controller.cancel('subscription'), isFalse);
      final retry = controller.load();
      completeSnapshot(repo, 2, entries: []);
      await retry;
      expect(repo.cancellations, hasLength(1));
    },
  );

  test(
    'disposed subscriptions discard late data and plan refresh callbacks',
    () async {
      final repo = SubscriptionTestRepository();
      var changes = 0;
      final controller = SubscriptionsController(
        repo,
        country: 'UG',
        onPlanChanged: () => changes++,
      );
      final load = controller.load();
      controller.dispose();
      completeSnapshot(repo, 0);
      await load;
      expect(changes, 0);
      await controller.load();
      expect(repo.pages, hasLength(1));
    },
  );

  test(
    'selection initializes confirmed IDs and rejects unknown listings',
    () async {
      final repo = SubscriptionTestRepository();
      final controller = ListingSelectionController(repo, (
        country: 'UG',
        organization: null,
      ));
      addTearDown(controller.dispose);
      final load = controller.load();
      repo.options.single.result.complete(subscriptionOptions());
      await load;
      expect(controller.state.selected, {'a'});
      expect(() => controller.state.selected.clear(), throwsUnsupportedError);
      controller.select('foreign', true);
      expect(controller.state.selected, {'a'});
      controller.select('b', true);
      expect(controller.state.canSave, isFalse);
      expect(await controller.save(), isFalse);
      expect(repo.selections, isEmpty);
      controller.select('a', false);
      expect(controller.state.canSave, isTrue);
    },
  );

  for (final options in [
    subscriptionOptions(limit: null),
    subscriptionOptions(empty: true),
  ]) {
    test(
      'unconfigured limits and empty option lists cannot be saved: ${options.limit}/${options.listings.length}',
      () async {
        final repo = SubscriptionTestRepository();
        final controller = ListingSelectionController(repo, (
          country: 'UG',
          organization: null,
        ));
        addTearDown(controller.dispose);
        final load = controller.load();
        repo.options.single.result.complete(options);
        await load;
        expect(await controller.save(), isFalse);
        expect(repo.selections, isEmpty);
      },
    );
  }

  test(
    'zero allowance still permits deliberately making all listings unavailable',
    () async {
      final repo = SubscriptionTestRepository();
      final controller = ListingSelectionController(repo, (
        country: 'UG',
        organization: null,
      ));
      addTearDown(controller.dispose);
      final load = controller.load();
      repo.options.single.result.complete(subscriptionOptions(limit: 0));
      await load;
      controller.select('a', false);
      expect(controller.state.canSave, isTrue);
      final save = controller.save();
      expect(repo.selections.single.ids, isEmpty);
      repo.selections.single.result.complete();
      await save;
    },
  );

  test(
    'save uses an immutable snapshot, suppresses duplicates and refreshes once',
    () async {
      final repo = SubscriptionTestRepository();
      var refreshes = 0;
      final controller = ListingSelectionController(repo, (
        country: 'KE',
        organization: 'org',
      ), onSaved: () => refreshes++);
      addTearDown(controller.dispose);
      final load = controller.load();
      repo.options.single.result.complete(subscriptionOptions());
      await load;
      final save = controller.save();
      controller.select('a', false);
      await controller.load();
      expect(await controller.save(), isFalse);
      expect(repo.selections.single.scope, (
        country: 'KE',
        organization: 'org',
      ));
      expect(repo.selections.single.ids, ['a']);
      expect(() => repo.selections.single.ids.clear(), throwsUnsupportedError);
      expect(refreshes, 0);
      repo.selections.single.result.complete();
      expect(await save, isTrue);
      expect(controller.state.saved, isTrue);
      expect(refreshes, 1);
      expect(await controller.save(), isFalse);
    },
  );

  test('failed save preserves choices for a manual retry', () async {
    final repo = SubscriptionTestRepository();
    final controller = ListingSelectionController(repo, (
      country: 'UG',
      organization: null,
    ));
    addTearDown(controller.dispose);
    final load = controller.load();
    repo.options.single.result.complete(subscriptionOptions());
    await load;
    controller.select('a', false);
    controller.select('b', true);
    final save = controller.save();
    repo.selections.single.result.completeError(
      const SubscriptionFailure('Verification is required.'),
    );
    expect(await save, isFalse);
    expect(controller.state.selected, {'b'});
    expect(controller.state.commandError, 'Verification is required.');
    final retry = controller.save();
    expect(repo.selections.last.ids, ['b']);
    repo.selections.last.result.complete();
    expect(await retry, isTrue);
  });

  test('late selection options cannot overwrite a newer retry', () async {
    final repo = SubscriptionTestRepository();
    final controller = ListingSelectionController(repo, (
      country: 'UG',
      organization: null,
    ));
    addTearDown(controller.dispose);
    final old = controller.load();
    final latest = controller.load();
    repo.options.last.result.complete(subscriptionOptions(limit: 3));
    await latest;
    controller.select('b', true);
    repo.options.first.result.complete(subscriptionOptions());
    await old;
    expect(controller.state.selected, {'a', 'b'});
    expect(controller.state.result.requireValue.limit, 3);
  });

  test(
    'disposing during a save discards navigation success and feed updates',
    () async {
      final repo = SubscriptionTestRepository();
      var refreshes = 0;
      final controller = ListingSelectionController(repo, (
        country: 'UG',
        organization: null,
      ), onSaved: () => refreshes++);
      final load = controller.load();
      repo.options.single.result.complete(subscriptionOptions());
      await load;
      final save = controller.save();
      controller.dispose();
      repo.selections.single.result.complete();
      expect(await save, isFalse);
      expect(refreshes, 0);
    },
  );
}
