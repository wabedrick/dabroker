import 'dart:async';
import 'package:broker_app/features/marketplace/models/marketplace_verification.dart';
import 'package:broker_app/features/marketplace/providers/verification_controller.dart';
import 'package:broker_app/features/marketplace/repositories/verification_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

VerificationOverview overview({
  bool ownerVerified = false,
  bool emailVerified = false,
  EvidencePolicy? policy = const EvidencePolicy(
    version: 'v2',
    retentionDays: 90,
  ),
  List<VerificationCase> cases = const [],
}) => VerificationOverview(
  cases: cases,
  ownerVerified: ownerVerified,
  emailVerified: emailVerified,
  policy: policy,
);

class FakeVerificationRepository implements VerificationRepository {
  final overviews = <Completer<VerificationOverview>>[];
  final rules = <(VerificationKind, String, Completer<EvidenceRequirements>)>[];
  final commands = <(String, Object?, Completer<void>)>[];

  @override
  Future<VerificationOverview> overview() {
    final result = Completer<VerificationOverview>();
    overviews.add(result);
    return result.future;
  }

  @override
  Future<EvidenceRequirements> requirements(
    VerificationKind kind,
    String subject,
  ) {
    final result = Completer<EvidenceRequirements>();
    rules.add((kind, subject, result));
    return result.future;
  }

  Future<void> _command(String name, Object? payload) {
    final result = Completer<void>();
    commands.add((name, payload, result));
    return result.future;
  }

  @override
  Future<void> sendEmailCode() => _command('send', null);

  @override
  Future<void> verifyEmail(String code) => _command('verify', code);

  @override
  Future<void> submit(
    VerificationTarget target, {
    required String consentVersion,
    required List<EvidenceFile> documents,
  }) => _command('submit', (
    target,
    consentVersion,
    documents.map((file) => file.name).toList(),
  ));
}

const _identity = (
  kind: VerificationKind.identity,
  subject: null,
  employeeId: null,
);
const _photo = EvidenceFile(path: 'a', name: 'a.jpg');

void main() {
  late FakeVerificationRepository repository;
  setUp(() => repository = FakeVerificationRepository());

  Future<VerificationController> ready({
    VerificationTarget target = _identity,
    VerificationOverview? result,
  }) async {
    final controller = VerificationController(repository, target);
    unawaited(controller.loadOverview());
    repository.overviews.last.complete(result ?? overview());
    await pumpEventQueue();
    return controller;
  }

  test('general evidence needs one to four documents without a request', () {
    final controller = VerificationController(repository, _identity);
    controller.loadRequirements();
    expect(repository.rules, isEmpty);
    final rule = controller.state.requirements.requireValue;
    expect((rule.minimumDocuments, rule.maximumDocuments), (1, 4));
  });

  test(
    'listing requirements load for the subject and can be retried',
    () async {
      final controller = VerificationController(repository, (
        kind: VerificationKind.property,
        subject: 'property-1',
        employeeId: null,
      ));
      unawaited(controller.loadRequirements());
      expect(repository.rules.single.$1, VerificationKind.property);
      expect(repository.rules.single.$2, 'property-1');
      repository.rules.single.$3.completeError(
        const VerificationFailure('offline'),
      );
      await pumpEventQueue();
      expect(controller.state.requirements.hasError, isTrue);
      unawaited(controller.loadRequirements());
      expect(controller.state.requirements.isLoading, isTrue);
      repository.rules.last.$3.complete(
        EvidenceRequirements(minimumDocuments: 3, instructions: 'Title deed'),
      );
      await pumpEventQueue();
      expect(controller.state.requirements.requireValue.minimumDocuments, 3);
    },
  );

  test('a listing route without a subject fails without a request', () async {
    final controller = VerificationController(repository, (
      kind: VerificationKind.lodging,
      subject: null,
      employeeId: null,
    ));
    await controller.loadRequirements();
    expect(repository.rules, isEmpty);
    expect(controller.state.requirements.hasError, isTrue);
  });

  test('only the latest status check may update the overview', () async {
    final controller = VerificationController(repository, _identity);
    unawaited(controller.loadOverview());
    unawaited(controller.loadOverview());
    repository.overviews.last.complete(overview(ownerVerified: true));
    await pumpEventQueue();
    repository.overviews.first.complete(overview());
    await pumpEventQueue();
    expect(controller.state.overview.requireValue.ownerVerified, isTrue);
  });

  test('a refresh keeps the last status visible while loading', () async {
    final controller = await ready(result: overview(ownerVerified: true));
    unawaited(controller.loadOverview());
    expect(controller.state.overview.isLoading, isTrue);
    expect(controller.state.overview.valueOrNull?.ownerVerified, isTrue);
  });

  test('consent survives a refresh but not a changed storage policy', () async {
    final controller = await ready();
    controller.setConsent(true);
    unawaited(controller.loadOverview());
    repository.overviews.last.complete(overview());
    await pumpEventQueue();
    expect(controller.state.consent, isTrue);
    unawaited(controller.loadOverview());
    repository.overviews.last.complete(
      overview(policy: const EvidencePolicy(version: 'v3', retentionDays: 90)),
    );
    await pumpEventQueue();
    expect(controller.state.consent, isFalse);
  });

  test('submission requires consent, a policy and enough documents', () async {
    final controller = await ready();
    expect(controller.state.canSubmit, isFalse);
    controller.addDocument(_photo);
    expect(controller.state.canSubmit, isFalse);
    controller.setConsent(true);
    expect(controller.state.canSubmit, isTrue);
    expect(
      await (await ready(result: overview(policy: null))).submit(),
      isFalse,
    );
    for (var i = 0; i < 5; i++) {
      controller.addDocument(_photo);
    }
    expect(controller.state.documents, hasLength(4));
    expect(controller.state.canAddDocument, isFalse);
  });

  test('a successful submission clears the form and refreshes', () async {
    final controller = await ready(result: overview(ownerVerified: true));
    controller.startIdentityUpdate();
    controller
      ..addDocument(_photo)
      ..addDocument(const EvidenceFile(path: 'b', name: 'b.jpg'))
      ..setConsent(true);
    final submitted = controller.submit();
    expect(controller.state.busy, isTrue);
    expect(await controller.submit(), isFalse, reason: 'duplicate tap');
    expect(repository.commands, hasLength(1));
    final (name, payload, result) = repository.commands.single;
    expect(name, 'submit');
    final (target, version, files) =
        payload! as (VerificationTarget, String, List<String>);
    expect((target, version), (_identity, 'v2'));
    expect(files, ['a.jpg', 'b.jpg']);
    result.complete();
    expect(await submitted, isTrue);
    expect(controller.state.busy, isFalse);
    expect(controller.state.documents, isEmpty);
    expect(controller.state.consent, isFalse);
    expect(controller.state.updateIdentity, isFalse);
    expect(repository.overviews, hasLength(2));
  });

  test('a failed submission keeps the selection for a manual retry', () async {
    final controller = await ready();
    controller
      ..addDocument(_photo)
      ..setConsent(true);
    final submitted = controller.submit();
    repository.commands.single.$3.completeError(
      const VerificationFailure('Upload too large'),
    );
    expect(await submitted, isFalse);
    expect(controller.state.commandError, 'Upload too large');
    expect(controller.state.documents, hasLength(1));
    expect(controller.state.consent, isTrue);
    expect(repository.overviews, hasLength(1), reason: 'no automatic retry');
    final retry = controller.submit();
    expect(controller.state.commandError, isNull);
    repository.commands.last.$3.complete();
    expect(await retry, isTrue);
  });

  test('expired consent hides the old policy and asks again', () async {
    final controller = await ready();
    controller
      ..addDocument(_photo)
      ..setConsent(true);
    final submitted = controller.submit();
    repository.commands.single.$3.completeError(
      const VerificationFailure('Policy changed', consentExpired: true),
    );
    await pumpEventQueue();
    expect(controller.state.consent, isFalse);
    expect(controller.state.policy, isNull);
    expect(controller.state.canSubmit, isFalse);
    repository.overviews.last.complete(
      overview(policy: const EvidencePolicy(version: 'v3', retentionDays: 30)),
    );
    expect(await submitted, isFalse);
    expect(controller.state.policy?.version, 'v3');
    expect(controller.state.documents, hasLength(1));
  });

  test('email verification trims the code and marks the contact', () async {
    final controller = await ready();
    expect(await controller.verifyEmail('12a'), isFalse);
    expect(repository.commands, isEmpty);
    final verified = controller.verifyEmail(' 123456 ');
    expect(repository.commands.single.$2, '123456');
    repository.commands.single.$3.complete();
    expect(await verified, isTrue);
    expect(controller.state.overview.requireValue.emailVerified, isTrue);
  });

  test('unexpected errors show a generic message', () async {
    final controller = await ready();
    final sent = controller.sendEmailCode();
    repository.commands.single.$3.completeError(StateError('boom'));
    expect(await sent, isFalse);
    expect(controller.state.commandError, 'Could not complete the request.');
  });

  test('disposed controllers ignore late replies and commands', () async {
    final controller = await ready();
    final sent = controller.sendEmailCode();
    unawaited(controller.loadOverview());
    controller.dispose();
    repository.commands.single.$3.complete();
    repository.overviews.last.complete(overview(ownerVerified: true));
    expect(await sent, isFalse);
    await pumpEventQueue();
    expect(repository.commands, hasLength(1));
  });
}
