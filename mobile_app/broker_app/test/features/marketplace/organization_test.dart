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
}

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
