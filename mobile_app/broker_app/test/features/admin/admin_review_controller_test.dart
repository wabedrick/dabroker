import 'dart:async';
import 'package:broker_app/features/admin/data/admin_review_repository.dart';
import 'package:broker_app/features/admin/models/admin_review.dart';
import 'package:broker_app/features/admin/providers/admin_review_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repository implements AdminReviewRepository {
  final pages = <(AdminReviewQuery, Completer<AdminReviewPage>)>[];
  final writes = <(String, Object?, Completer<Object?>)>[];

  @override
  Future<AdminReviewPage> fetch(AdminReviewQuery query) {
    final result = Completer<AdminReviewPage>();
    pages.add((query, result));
    return result.future;
  }

  Future<T> _write<T>(String name, Object? payload) {
    final result = Completer<Object?>();
    writes.add((name, payload, result));
    return result.future.then((value) => value as T);
  }

  @override
  Future<void> decide(
    AdminReviewItem item, {
    required bool deletion,
    required String status,
    String? reason,
    bool locationConfirmed = false,
  }) =>
      _write('decide', (item.id, deletion, status, reason, locationConfirmed));

  @override
  Future<EvidenceDocument> evidence(String caseId, String documentId) =>
      _write('evidence', (caseId, documentId));

  @override
  Future<void> verifyInPerson(
    InPersonTarget target, {
    required String reason,
    bool locationConfirmed = false,
  }) => _write('in-person', (target, reason, locationConfirmed));
}

AdminReviewItem item({
  String id = 'case-1',
  String kind = 'identity',
  String status = 'pending',
  int? submittedBy = 7,
}) => AdminReviewItem(
  id: id,
  kind: kind,
  status: status,
  submittedBy: submittedBy,
);

AdminReviewPage page([List<AdminReviewItem>? items]) =>
    AdminReviewPage(items: items ?? [item()], lastPage: 3);

void main() {
  group('decision policy', () {
    List<String> decisions(
      AdminReviewItem value, {
      bool deletions = false,
      bool superAdmin = false,
      int? reviewer = 1,
      bool allow = true,
    }) => availableDecisions(
      value,
      deletions: deletions,
      superAdmin: superAdmin,
      reviewerId: reviewer,
      allowDecisions: allow,
    );

    test('verification decisions follow the case status', () {
      expect(decisions(item()), ['under_review', 'approved', 'rejected']);
      expect(decisions(item(status: 'under_review')), ['approved', 'rejected']);
      expect(decisions(item(status: 'approved')), ['suspended']);
      expect(decisions(item(status: 'rejected')), isEmpty);
      expect(decisions(item(), allow: false), isEmpty);
    });

    test('administrators cannot decide their own submissions', () {
      expect(decisions(item(submittedBy: 1), superAdmin: true), isEmpty);
      expect(isOwnSubmission(item(submittedBy: 1), 1), isTrue);
      expect(isOwnSubmission(item(submittedBy: null), null), isFalse);
    });

    test('only super admins decide pending deletions', () {
      expect(decisions(item(), deletions: true), isEmpty);
      expect(decisions(item(), deletions: true, superAdmin: true), [
        'approved',
        'rejected',
      ]);
      expect(
        decisions(item(status: 'approved'), deletions: true, superAdmin: true),
        isEmpty,
      );
    });

    test('decisions require a reason, reviewed evidence and location', () {
      bool ready(
        String decision, {
        AdminReviewItem? value,
        bool deletions = false,
        String reason = '',
        bool reviewed = false,
        bool location = false,
      }) => decisionReady(
        decision,
        value ?? item(),
        deletions: deletions,
        reason: reason,
        evidenceReviewed: reviewed,
        locationConfirmed: location,
      );
      expect(ready('rejected', reason: ' bad '), isFalse);
      expect(ready('suspended', reason: 'Expired ID'), isTrue);
      expect(ready('approved'), isFalse);
      expect(ready('approved', reviewed: true), isTrue);
      final ownership = item(kind: 'ownership');
      expect(ready('approved', value: ownership, reviewed: true), isFalse);
      expect(
        ready('approved', value: ownership, reviewed: true, location: true),
        isTrue,
      );
      expect(ready('approved', deletions: true), isTrue);
      expect(ready('under_review'), isTrue);
    });
  });

  group('review queue', () {
    late _Repository repository;
    late int changes;
    late AdminReviewController controller;
    setUp(() {
      repository = _Repository();
      changes = 0;
      controller = AdminReviewController(repository, (
        deletions: false,
        propertyId: null,
        lodgingId: null,
      ), onChanged: () => changes++);
    });

    Future<void> loaded([AdminReviewPage? value]) async {
      unawaited(controller.load());
      repository.pages.last.$2.complete(value ?? page());
      await pumpEventQueue();
    }

    test('changing a filter returns to page one', () async {
      await loaded();
      unawaited(controller.load(page: 3));
      expect(repository.pages.last.$1.page, 3);
      unawaited(controller.load(kind: 'ownership'));
      expect(repository.pages.last.$1.page, 1);
      expect(repository.pages.last.$1.kind, 'ownership');
      unawaited(controller.load(status: 'bogus'));
      unawaited(controller.load(page: 0));
      expect(repository.pages, hasLength(3));
    });

    test('only the latest page request may update the queue', () async {
      unawaited(controller.load(page: 1));
      unawaited(controller.load(page: 2));
      repository.pages.last.$2.complete(page([item(id: 'second')]));
      await pumpEventQueue();
      repository.pages.first.$2.complete(page([item(id: 'first')]));
      await pumpEventQueue();
      expect(controller.state.page, 2);
      expect(controller.state.result.requireValue.items.single.id, 'second');
    });

    test('a saved decision refreshes the queue and dependants', () async {
      await loaded();
      final saved = controller.decide(
        item(),
        'approved',
        reason: 'Looks right',
        locationConfirmed: true,
      );
      expect(controller.state.busyItem, 'case-1');
      expect(await controller.decide(item(id: 'other'), 'rejected'), isFalse);
      expect(repository.writes, hasLength(1));
      expect(repository.writes.single.$2, (
        'case-1',
        false,
        'approved',
        'Looks right',
        true,
      ));
      repository.writes.single.$3.complete();
      await pumpEventQueue();
      expect(repository.pages, hasLength(2), reason: 'queue reloaded');
      repository.pages.last.$2.complete(page([]));
      expect(await saved, isTrue);
      expect(changes, 1);
      expect(controller.state.busy, isFalse);
    });

    test('a failed decision is shown on its card and can be retried', () async {
      await loaded();
      final failed = controller.decide(item(), 'approved');
      repository.writes.single.$3.completeError(
        const AdminReviewFailure('This request needs another review.'),
      );
      expect(await failed, isFalse);
      expect(controller.state.itemErrors, {
        'case-1': 'This request needs another review.',
      });
      expect(repository.pages, hasLength(1), reason: 'no automatic reload');
      expect(changes, 0);
      unawaited(controller.decide(item(), 'approved'));
      expect(controller.state.itemErrors, isEmpty);
    });

    test('evidence downloads mark the card busy and report failures', () async {
      await loaded();
      final opened = controller.evidence(item(), 'doc-1');
      expect(controller.state.busyItem, 'case-1');
      repository.writes.single.$3.complete(EvidenceDocument([1, 2, 3]));
      expect((await opened)?.bytes, [1, 2, 3]);
      expect(controller.state.busy, isFalse);
      final failed = controller.evidence(item(), 'doc-2');
      repository.writes.last.$3.completeError(StateError('boom'));
      expect(await failed, isNull);
      expect(
        controller.state.itemErrors['case-1'],
        'Could not complete the request.',
      );
    });

    test('a disposed queue ignores late replies', () async {
      unawaited(controller.load());
      final saved = controller.decide(item(), 'approved');
      controller.dispose();
      repository.pages.single.$2.complete(page());
      repository.writes.single.$3.complete();
      expect(await saved, isFalse);
      expect(changes, 0);
    });
  });

  group('in-person verification', () {
    late _Repository repository;
    late Reviewer reviewer;
    late InPersonVerificationController controller;
    const target = (lodging: true, id: 'stay');
    const reason = 'Visited the lodging and met the host.';
    setUp(() {
      repository = _Repository();
      reviewer = (id: 1, superAdmin: true);
      controller = InPersonVerificationController(
        repository,
        target,
        currentReviewer: () => reviewer,
      );
    });

    test('requires a reason, identity and lodging confirmations', () async {
      expect(
        await controller.verify(reason: 'short', identityConfirmed: true),
        isFalse,
      );
      expect(
        await controller.verify(reason: reason, identityConfirmed: true),
        isFalse,
        reason: 'lodging location not confirmed',
      );
      expect(repository.writes, isEmpty);
      final verified = controller.verify(
        reason: reason,
        identityConfirmed: true,
        locationConfirmed: true,
      );
      expect(controller.state.busy, isTrue);
      expect(repository.writes.single.$2, (target, reason, true));
      repository.writes.single.$3.complete();
      expect(await verified, isTrue);
    });

    test('another account cannot reuse the open review', () async {
      reviewer = (id: 2, superAdmin: true);
      expect(
        await controller.verify(
          reason: reason,
          identityConfirmed: true,
          locationConfirmed: true,
        ),
        isFalse,
      );
      expect(repository.writes, isEmpty);
      expect(
        controller.state.error,
        InPersonVerificationController.accountChanged,
      );
    });

    test(
      'losing super admin during the request is not reported as done',
      () async {
        final verified = controller.verify(
          reason: reason,
          identityConfirmed: true,
          locationConfirmed: true,
        );
        reviewer = (id: 1, superAdmin: false);
        repository.writes.single.$3.complete();
        expect(await verified, isFalse);
        expect(
          controller.state.error,
          InPersonVerificationController.accountChanged,
        );
      },
    );

    test('a failure stays visible and can be retried', () async {
      final failed = controller.verify(
        reason: reason,
        identityConfirmed: true,
        locationConfirmed: true,
      );
      repository.writes.single.$3.completeError(
        const AdminReviewFailure('This request needs another review.'),
      );
      expect(await failed, isFalse);
      expect(controller.state.error, 'This request needs another review.');
      final retry = controller.verify(
        reason: reason,
        identityConfirmed: true,
        locationConfirmed: true,
      );
      expect(controller.state.error, isNull);
      repository.writes.last.$3.complete();
      expect(await retry, isTrue);
    });
  });
}
