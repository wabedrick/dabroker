import 'dart:async';

import 'package:broker_app/features/marketplace/models/organization.dart';
import 'package:broker_app/features/marketplace/providers/organization_controller.dart';
import 'package:broker_app/features/marketplace/repositories/dio_organization_repository.dart';
import 'package:broker_app/features/marketplace/repositories/organization_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Fake implements OrganizationRepository {
  final orgPages = <Completer<OrganizationPage<OrganizationSummary>>>[];
  final memberPages = <Completer<OrganizationPage<OrganizationMember>>>[];
  final commands = <String>[];
  Object? commandError;
  Object? invitationError;
  List<OrganizationInvitation> pendingInvitations = const [];

  @override
  Future<OrganizationPage<OrganizationSummary>> organizations({int page = 1}) =>
      (orgPages..add(Completer())).last.future;
  @override
  Future<OrganizationPage<OrganizationMember>> members(
    String organizationId, {
    int page = 1,
  }) => (memberPages..add(Completer())).last.future;
  Future<void> _command(String name) async {
    commands.add(name);
    if (commandError != null) throw commandError!;
  }

  @override
  Future<void> register(String legalName) => _command('register $legalName');
  @override
  Future<void> addMember(String organizationId, int userId) =>
      _command('add $organizationId $userId');
  @override
  Future<void> revokeMember(String organizationId, int userId) =>
      _command('revoke $organizationId $userId');
  @override
  Future<OrganizationPage<OrganizationInvitation>> invitations({
    int page = 1,
  }) async {
    if (invitationError != null) throw invitationError!;
    return OrganizationPage(items: pendingInvitations, page: 1, hasNext: false);
  }

  @override
  Future<void> acceptInvitation(String organizationId) =>
      _command('accept $organizationId');
  @override
  Future<void> declineInvitation(String organizationId) =>
      _command('decline $organizationId');
}

const _invite = OrganizationInvitation(id: 'org-2', name: 'Lake Estates');

OrganizationSummary org({bool rep = true, bool canList = true}) =>
    OrganizationSummary(
      id: 'org',
      name: 'Garden Homes',
      isRepresentative: rep,
      canList: canList,
    );

void main() {
  group('repository', () {
    late Dio dio;
    late List<RequestOptions> requests;
    late Object? Function(RequestOptions) reply;
    setUp(() {
      dio = Dio();
      requests = [];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            requests.add(request);
            handler.resolve(
              Response(requestOptions: request, data: reply(request)),
            );
          },
        ),
      );
    });

    test('organizations and members are typed with paging', () async {
      reply = (request) => request.path.endsWith('/members')
          ? {
              'current_page': 1,
              'next_page_url': null,
              'data': [
                {'user_id': 7, 'name': 'Amina'},
              ],
            }
          : {
              'current_page': 2,
              'next_page_url': 'https://example.test?page=3',
              'data': [
                {
                  'id': 'org-1',
                  'legal_name': 'Garden Homes',
                  'is_representative': true,
                  'can_list': false,
                },
              ],
            };
      final repository = DioOrganizationRepository(dio);
      final orgs = await repository.organizations(page: 2);
      expect((orgs.page, orgs.hasNext), (2, true));
      expect(orgs.items.single.isRepresentative, isTrue);
      expect(orgs.items.single.canList, isFalse);
      final members = await repository.members('org 1');
      expect(members.items.single.userId, 7);
      expect(members.hasNext, isFalse);
      expect(requests.map((r) => r.path), [
        '/marketplace/organizations',
        '/marketplace/organizations/org%201/members',
      ]);
      expect(requests.first.queryParameters, {'page': 2});
    });

    test('commands send the expected requests', () async {
      reply = (_) => null;
      final repository = DioOrganizationRepository(dio);
      await repository.register('  Garden Homes ');
      await repository.addMember('org', 7);
      await repository.revokeMember('org', 7);
      expect(requests.map((r) => '${r.method} ${r.path}'), [
        'POST /marketplace/organizations',
        'POST /marketplace/organizations/org/members',
        'DELETE /marketplace/organizations/org/members/7',
      ]);
      expect(requests.first.data, {'legal_name': 'Garden Homes'});
      expect(requests[1].data, {'user_id': 7});
    });

    test('member status and invitations are typed', () async {
      reply = (request) => request.path.endsWith('/members')
          ? {
              'current_page': 1,
              'next_page_url': null,
              'data': [
                {'user_id': 7, 'name': 'Amina', 'status': 'pending'},
                {'user_id': 8, 'name': 'Brian', 'status': 'accepted'},
                {'user_id': 9, 'name': 'Carol'},
              ],
            }
          : {
              'current_page': 1,
              'next_page_url': null,
              'data': [
                {'id': 'org-2', 'legal_name': 'Lake Estates'},
              ],
            };
      final repository = DioOrganizationRepository(dio);
      final members = await repository.members('org');
      expect(members.items.map((m) => m.pending), [true, false, false]);
      final invitations = await repository.invitations();
      expect(invitations.items.single.id, 'org-2');
      expect(invitations.items.single.name, 'Lake Estates');
      expect(requests.last.path, '/marketplace/organization-invitations');
    });

    test('unknown member status is rejected', () async {
      reply = (_) => {
        'current_page': 1,
        'data': [
          {'user_id': 7, 'name': 'Amina', 'status': 'owner'},
        ],
      };
      await expectLater(
        DioOrganizationRepository(dio).members('org'),
        throwsA(isA<OrganizationFailure>()),
      );
    });

    test('invitation answers post to the organization', () async {
      reply = (_) => null;
      final repository = DioOrganizationRepository(dio);
      await repository.acceptInvitation('org 2');
      await repository.declineInvitation('org-3');
      expect(requests.map((r) => '${r.method} ${r.path}'), [
        'POST /marketplace/organization-invitations/org%202/accept',
        'POST /marketplace/organization-invitations/org-3/decline',
      ]);
    });

    test('malformed records fail with a readable message', () async {
      reply = (_) => {
        'data': [
          {'id': 'org-1'},
        ],
      };
      await expectLater(
        DioOrganizationRepository(dio).organizations(),
        throwsA(isA<OrganizationFailure>()),
      );
    });
  });

  test('owner selection follows authorization and representative rules', () {
    expect(org().selectable(representativeOnly: false), isTrue);
    expect(org(canList: false).selectable(representativeOnly: false), isFalse);
    expect(org(rep: false).selectable(representativeOnly: true), isFalse);
    expect(org(rep: false).selectable(representativeOnly: false), isTrue);
  });

  group('controller', () {
    late _Fake repository;
    setUp(() => repository = _Fake());

    test('only the latest page may update the list', () async {
      final controller = OrganizationsController(repository);
      unawaited(controller.load(page: 1));
      unawaited(controller.load(page: 2));
      repository.orgPages.last.complete(
        OrganizationPage(items: [org()], page: 2, hasNext: false),
      );
      await pumpEventQueue();
      repository.orgPages.first.complete(
        OrganizationPage(items: const [], page: 1, hasNext: true),
      );
      await pumpEventQueue();
      expect(controller.state.page, 2);
      expect(controller.state.organizations.value!.items, hasLength(1));
    });

    test('employee IDs are validated before any request', () async {
      final controller = OrganizationsController(
        repository,
        organizationId: 'org',
      );
      expect(await controller.add('abc'), AddOutcome.invalid);
      expect(await controller.add('0'), AddOutcome.invalid);
      expect(repository.commands, isEmpty);
      final added = controller.add(' 7 ');
      await pumpEventQueue();
      expect(repository.commands, ['add org 7']);
      repository.memberPages.last.complete(
        OrganizationPage(items: const [], page: 1, hasNext: false),
      );
      expect(await added, AddOutcome.added);
    });

    test('failures are reported and nothing reloads', () async {
      final controller = OrganizationsController(repository);
      repository.commandError = const OrganizationFailure('Name taken');
      expect(await controller.add('Garden Homes'), AddOutcome.failed);
      expect(controller.state.commandError, 'Name taken');
      expect(controller.state.busy, isFalse);
      expect(repository.orgPages, isEmpty);
    });

    test('invitations load with the organization list', () async {
      repository.pendingInvitations = const [_invite];
      final controller = OrganizationsController(repository);
      unawaited(controller.load());
      repository.orgPages.single.complete(
        OrganizationPage(items: [org()], page: 1, hasNext: false),
      );
      await pumpEventQueue();
      expect(controller.state.invitations.single.name, 'Lake Estates');
    });

    test('an invitation failure does not hide the organizations', () async {
      repository.invitationError = const OrganizationFailure('offline');
      final controller = OrganizationsController(repository);
      unawaited(controller.load());
      repository.orgPages.single.complete(
        OrganizationPage(items: [org()], page: 1, hasNext: false),
      );
      await pumpEventQueue();
      expect(controller.state.organizations.value!.items, hasLength(1));
      expect(controller.state.invitations, isEmpty);
    });

    test('accepting or declining answers then reloads the list', () async {
      final controller = OrganizationsController(repository);
      final accepted = controller.accept(_invite);
      await pumpEventQueue();
      expect(repository.commands, ['accept org-2']);
      repository.orgPages.last.complete(
        OrganizationPage(items: [org()], page: 1, hasNext: false),
      );
      expect(await accepted, AddOutcome.added);
      final declined = controller.decline(_invite);
      await pumpEventQueue();
      repository.orgPages.last.complete(
        OrganizationPage(items: const [], page: 1, hasNext: false),
      );
      expect(await declined, AddOutcome.added);
      expect(repository.commands, ['accept org-2', 'decline org-2']);
    });

    test('the employee view cannot answer invitations', () async {
      final controller = OrganizationsController(
        repository,
        organizationId: 'org',
      );
      expect(await controller.accept(_invite), AddOutcome.failed);
      expect(repository.commands, isEmpty);
    });

    test('a disposed controller ignores late pages', () async {
      final controller = OrganizationsController(repository);
      unawaited(controller.load());
      controller.dispose();
      repository.orgPages.single.complete(
        OrganizationPage(items: [org()], page: 1, hasNext: false),
      );
      await pumpEventQueue();
    });
  });
}
