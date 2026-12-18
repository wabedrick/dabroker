import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/organization.dart';
import '../repositories/organization_repository.dart';

enum AddOutcome { added, invalid, failed }

class OrganizationsState {
  const OrganizationsState({
    this.page = 1,
    this.organizations = const AsyncLoading(),
    this.members = const AsyncLoading(),
    this.invitations = const [],
    this.busy = false,
    this.commandError,
  });
  final int page;
  final AsyncValue<OrganizationPage<OrganizationSummary>> organizations;
  final AsyncValue<OrganizationPage<OrganizationMember>> members;

  /// Staff invitations waiting for this account (organizations view only).
  final List<OrganizationInvitation> invitations;
  final bool busy;
  final String? commandError;

  OrganizationsState copyWith({
    int? page,
    AsyncValue<OrganizationPage<OrganizationSummary>>? organizations,
    AsyncValue<OrganizationPage<OrganizationMember>>? members,
    List<OrganizationInvitation>? invitations,
    bool? busy,
    String? Function()? commandError,
  }) => OrganizationsState(
    page: page ?? this.page,
    organizations: organizations ?? this.organizations,
    members: members ?? this.members,
    invitations: invitations ?? this.invitations,
    busy: busy ?? this.busy,
    commandError: commandError == null ? this.commandError : commandError(),
  );
}

/// Lists the account's organizations, or one organization's employees when
/// [organizationId] is set, and runs the add/revoke commands for that view.
class OrganizationsController extends StateNotifier<OrganizationsState> {
  OrganizationsController(this._repository, {this.organizationId})
    : super(const OrganizationsState());
  final OrganizationRepository _repository;
  final String? organizationId;
  int _generation = 0;

  bool get managesMembers => organizationId != null;

  Future<void> load({int? page}) async {
    if (!mounted) return;
    final next = page ?? state.page;
    if (next < 1) return;
    final generation = ++_generation;
    state = state.copyWith(
      page: next,
      organizations: managesMembers ? null : const AsyncLoading(),
      members: managesMembers ? const AsyncLoading() : null,
    );
    try {
      if (managesMembers) {
        final result = await _repository.members(organizationId!, page: next);
        if (!mounted || generation != _generation) return;
        state = state.copyWith(page: result.page, members: AsyncData(result));
      } else {
        final results = await Future.wait([
          _repository.organizations(page: next),
          _pendingInvitations(),
        ]);
        if (!mounted || generation != _generation) return;
        final result = results[0] as OrganizationPage<OrganizationSummary>;
        state = state.copyWith(
          page: result.page,
          organizations: AsyncData(result),
          invitations: results[1] as List<OrganizationInvitation>,
        );
      }
    } catch (error, stack) {
      if (!mounted || generation != _generation) return;
      state = managesMembers
          ? state.copyWith(members: AsyncError(error, stack))
          : state.copyWith(organizations: AsyncError(error, stack));
    }
  }

  /// Registers an organization (by legal name) or adds an employee (by
  /// account ID), then reloads the first page.
  Future<AddOutcome> add(String input) async {
    final value = input.trim();
    if (!mounted || state.busy || value.isEmpty) return AddOutcome.invalid;
    int? employee;
    if (managesMembers) {
      employee = int.tryParse(value);
      if (employee == null || employee < 1) return AddOutcome.invalid;
    }
    return _command(
      () => managesMembers
          ? _repository.addMember(organizationId!, employee!)
          : _repository.register(value),
    );
  }

  /// Invitations never block the organization list: if they can't be
  /// loaded, the list still shows and the invitations appear on a reload.
  Future<List<OrganizationInvitation>> _pendingInvitations() async {
    try {
      return (await _repository.invitations()).items;
    } catch (_) {
      return const [];
    }
  }

  Future<AddOutcome> accept(OrganizationInvitation invitation) =>
      _answer(() => _repository.acceptInvitation(invitation.id));

  Future<AddOutcome> decline(OrganizationInvitation invitation) =>
      _answer(() => _repository.declineInvitation(invitation.id));

  Future<AddOutcome> _answer(Future<void> Function() action) async {
    if (!mounted || state.busy || managesMembers) return AddOutcome.failed;
    return _command(action);
  }

  Future<AddOutcome> revoke(OrganizationMember member) async {
    if (!mounted || state.busy || !managesMembers) return AddOutcome.failed;
    return _command(
      () => _repository.revokeMember(organizationId!, member.userId),
    );
  }

  Future<AddOutcome> _command(Future<void> Function() action) async {
    state = state.copyWith(busy: true, commandError: () => null);
    try {
      await action();
      if (!mounted) return AddOutcome.failed;
      state = state.copyWith(busy: false);
      await load(page: 1);
      return AddOutcome.added;
    } catch (error) {
      if (!mounted) return AddOutcome.failed;
      state = state.copyWith(
        busy: false,
        commandError: () => error is OrganizationFailure
            ? error.message
            : 'Could not complete the request.',
      );
      return AddOutcome.failed;
    }
  }
}
