import 'dart:async';

import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/saved_listings/models/saved_listing.dart';
import 'package:broker_app/features/saved_listings/providers/saved_listing_controller.dart';
import 'package:broker_app/features/saved_listings/repositories/saved_listings_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class _Repository implements SavedListingsRepository {
  final writes = <bool>[];
  final requests =
      <({String kind, int page, Completer<SavedListingsPage> result})>[];
  final write = Completer<void>();
  @override
  Future<void> setSaved(SavedListingKey listing, {required bool saved}) {
    writes.add(saved);
    return write.future;
  }

  @override
  Future<SavedListingsPage> fetchPage({
    required String kind,
    required int page,
  }) {
    final result = Completer<SavedListingsPage>();
    requests.add((kind: kind, page: page, result: result));
    return result.future;
  }
}

void main() {
  const key = (kind: 'properties', id: 'property');
  test('saving is confirmed once and then updates the shared feed', () async {
    final repo = _Repository();
    final updates = <bool>[];
    final controller = SavedListingController(repo, key, onSaved: updates.add);
    addTearDown(controller.dispose);
    final pending = controller.toggle(false);
    expect(controller.state.busy, isTrue);
    expect(controller.state.saved, isFalse);
    await controller.toggle(false);
    expect(repo.writes, [true]);
    expect(updates, isEmpty);
    repo.write.complete();
    expect(await pending, isTrue);
    expect(controller.state.busy, isFalse);
    expect(controller.state.saved, isTrue);
    expect(updates, [true]);
  });
  test(
    'failed removal keeps its previous saved status and publishes no update',
    () async {
      final repo = _Repository();
      final updates = <bool>[];
      final controller = SavedListingController(
        repo,
        key,
        onSaved: updates.add,
      );
      addTearDown(controller.dispose);
      final operation = controller.toggle(true);
      final assertion = expectLater(operation, throwsStateError);
      repo.write.completeError(StateError('Offline'));
      await assertion;
      expect(repo.writes, [false]);
      expect(controller.state.saved, isTrue);
      expect(controller.state.busy, isFalse);
      expect(updates, isEmpty);
    },
  );
  test(
    'finishing an old account save cannot update the new account feed',
    () async {
      final repo = _Repository();
      final updates = <bool>[];
      final controller = SavedListingController(
        repo,
        key,
        onSaved: updates.add,
      );
      final pending = controller.toggle(false);
      controller.dispose();
      repo.write.complete();
      await pending;
      expect(updates, isEmpty);
    },
  );
  test(
    'switching kinds resets pagination and ignores an older response',
    () async {
      final repo = _Repository();
      final controller = SavedListingsController(repo);
      addTearDown(controller.dispose);
      final old = controller.load(page: 3);
      final current = controller.load(kind: 'lodgings');
      expect(repo.requests.last.page, 1);
      final page = SavedListingsPage(items: [], lastPage: 2);
      repo.requests.last.result.complete(page);
      await current;
      repo.requests.first.result.complete(
        SavedListingsPage(
          items: [
            const SavedProperty(Property(id: 'old', title: 'Old account')),
          ],
          lastPage: 5,
        ),
      );
      await old;
      expect(controller.state.kind, 'lodgings');
      expect(controller.state.page, 1);
      expect(controller.state.result.requireValue, same(page));
    },
  );
  test('an older failure cannot replace a newer successful page', () async {
    final repo = _Repository();
    final controller = SavedListingsController(repo);
    addTearDown(controller.dispose);
    final old = controller.load();
    final current = controller.load(page: 2);
    repo.requests.last.result.complete(
      SavedListingsPage(items: [], lastPage: 2),
    );
    await current;
    repo.requests.first.result.completeError(StateError('Old request failed'));
    await old;
    expect(controller.state.page, 2);
    expect(controller.state.result.hasError, isFalse);
  });
  test('disposing the saved page safely ignores pending results', () async {
    final repo = _Repository();
    final controller = SavedListingsController(repo);
    final pending = controller.load();
    controller.dispose();
    repo.requests.single.result.complete(
      SavedListingsPage(items: [], lastPage: 1),
    );
    await pending;
  });
  test('a failed page can be retried with its original selection', () async {
    final repo = _Repository();
    final controller = SavedListingsController(repo);
    addTearDown(controller.dispose);
    final pending = controller.load(kind: 'lodgings', page: 2);
    repo.requests.single.result.completeError(StateError('Offline'));
    await pending;
    expect(controller.state.result.hasError, isTrue);
    final retry = controller.load();
    expect(repo.requests.last.kind, 'lodgings');
    expect(repo.requests.last.page, 2);
    repo.requests.last.result.complete(
      SavedListingsPage(items: [], lastPage: 2),
    );
    await retry;
    expect(controller.state.result.hasValue, isTrue);
  });
}
