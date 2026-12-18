import 'package:go_router/go_router.dart';
import 'package:broker_app/app/routes.dart';
import 'package:broker_app/features/marketplace/models/listing_organization.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/organization.dart';
import '../providers/organization_controller.dart';
import '../providers/organization_providers.dart';

class ListingOwnerField extends StatelessWidget {
  const ListingOwnerField({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final ListingOrganization? value;
  final ValueChanged<ListingOrganization?> onChanged;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: const Text('Property owner'),
    subtitle: Text(value?.name ?? 'I own this property'),
    trailing: value == null
        ? null
        : IconButton(
            tooltip: 'Switch to personal ownership',
            icon: const Icon(Icons.clear),
            onPressed: () => onChanged(null),
          ),
    onTap: () async {
      final selected = await Navigator.of(context).push<ListingOrganization>(
        MaterialPageRoute(
          builder: (_) => const OrganizationsScreen(selectOwner: true),
        ),
      );
      if (context.mounted && selected != null) onChanged(selected);
    },
  );
}

class OrganizationsScreen extends ConsumerStatefulWidget {
  const OrganizationsScreen({
    super.key,
    this.selectOwner = false,
    this.organization,
    this.representativeOnly = false,
  });
  final bool selectOwner;
  final bool representativeOnly;
  final ListingOrganization? organization;

  @override
  ConsumerState<OrganizationsScreen> createState() => _OrganizationsState();
}

class _OrganizationsState extends ConsumerState<OrganizationsScreen> {
  final _route = Object();

  OrganizationsKey get _key =>
      (route: _route, organizationId: widget.organization?.id);
  bool get _members => widget.organization != null;

  Future<void> _add(OrganizationsController controller) async {
    String input = '';
    final value = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(_members ? 'Invite employee' : 'Register organization'),
        content: TextField(
          autofocus: true,
          keyboardType: _members ? TextInputType.number : TextInputType.text,
          maxLength: _members ? 19 : 180,
          decoration: InputDecoration(
            labelText: _members ? 'Employee account ID' : 'Legal name',
          ),
          onChanged: (value) => input = value.trim(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, input),
            child: Text(_members ? 'Invite' : 'Add'),
          ),
        ],
      ),
    );
    if (!mounted || value == null || value.isEmpty) return;
    final outcome = await controller.add(value);
    if (!mounted || !_members) return;
    if (outcome == AddOutcome.invalid) {
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.warning(
          content: const Text('Enter a valid employee account ID.'),
        ),
      );
    } else if (outcome == AddOutcome.added) {
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.success(
          content: const Text(
            'Invitation sent. They get access once they accept it.',
          ),
        ),
      );
    }
  }

  Future<void> _answer(
    OrganizationsController controller,
    OrganizationInvitation invitation, {
    required bool accept,
  }) async {
    final outcome = accept
        ? await controller.accept(invitation)
        : await controller.decline(invitation);
    if (!mounted || outcome != AddOutcome.added) return;
    ScaffoldMessenger.of(context).showAppSnackBar(
      AppSnackBar.success(
        content: Text(
          accept
              ? 'You joined ${invitation.name}.'
              : 'Invitation from ${invitation.name} declined.',
        ),
      ),
    );
  }

  Widget _invitation(
    OrganizationInvitation invitation,
    OrganizationsController controller,
    bool busy,
  ) => Card(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(invitation.name, style: Theme.of(context).textTheme.titleMedium),
          const Text('Invited you to join as staff.'),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: busy
                    ? null
                    : () => _answer(controller, invitation, accept: false),
                child: const Text('Decline'),
              ),
              FilledButton(
                onPressed: busy
                    ? null
                    : () => _answer(controller, invitation, accept: true),
                child: const Text('Accept'),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Future<void> _revoke(
    OrganizationsController controller,
    OrganizationMember member,
  ) async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(
          member.pending
              ? 'Withdraw the invitation for ${member.name}?'
              : 'Revoke access for ${member.name}?',
        ),
        content: Text(
          member.pending
              ? 'They will no longer be able to accept it.'
              : 'This employee will lose access to the organization’s listings.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(
              member.pending ? 'Withdraw invitation' : 'Revoke access',
            ),
          ),
        ],
      ),
    );
    if (!mounted || remove != true) return;
    await controller.revoke(member);
  }

  void _verify(String kind, String subject, [int? employeeId]) => context.push(
    AppRoutes.verification(
      kind: kind,
      subject: subject,
      employeeId: employeeId,
    ),
  );

  Widget _member(
    OrganizationMember member,
    OrganizationsController controller,
    bool busy,
  ) => ListTile(
    title: Text(member.name),
    subtitle: Text(
      member.pending
          ? 'Account ${member.userId} · Invitation pending'
          : 'Account ${member.userId}',
    ),
    // Authorization evidence can only be filed once the invitation is accepted.
    onTap: member.pending
        ? null
        : () =>
              _verify('authorization', widget.organization!.id, member.userId),
    trailing: IconButton(
      icon: const Icon(Icons.person_remove_outlined),
      tooltip: member.pending ? 'Withdraw invitation' : 'Revoke access',
      onPressed: busy ? null : () => _revoke(controller, member),
    ),
  );

  Widget _organization(OrganizationSummary organization) {
    final eligible = organization.selectable(
      representativeOnly: widget.representativeOnly,
    );
    if (widget.selectOwner) {
      return ListTile(
        title: Text(organization.name),
        enabled: eligible,
        subtitle: eligible
            ? null
            : const Text('Verification or employee authorization required'),
        onTap: () => Navigator.pop(context, organization.asListingOwner),
      );
    }
    return ExpansionTile(
      title: Text(organization.name),
      subtitle: Text(
        eligible ? 'Authorized to list' : 'Listing authorization pending',
      ),
      children: [
        if (organization.isRepresentative) ...[
          ListTile(
            title: const Text('Verify organization'),
            onTap: () => _verify('organization', organization.id),
          ),
          ListTile(
            title: const Text('Manage employees'),
            onTap: () => context.push(
              AppRoutes.organizationMembers(
                organization.asListingOwner.id,
                name: organization.asListingOwner.name,
              ),
            ),
          ),
        ] else
          const ListTile(
            title: Text('Your representative manages employee authorization.'),
          ),
      ],
    );
  }

  Widget _list({
    required OrganizationsController controller,
    required OrganizationsState state,
    required List<Widget> rows,
    required bool hasNext,
  }) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      if (!_members && !widget.selectOwner && state.invitations.isNotEmpty) ...[
        Text('Invitations', style: Theme.of(context).textTheme.titleSmall),
        for (final invitation in state.invitations)
          _invitation(invitation, controller, state.busy),
        const SizedBox(height: 16),
      ],
      if (!widget.selectOwner)
        OutlinedButton(
          onPressed: state.busy ? null : () => _add(controller),
          child: Text(_members ? 'Invite employee' : 'Register organization'),
        ),
      if (_members && rows.isNotEmpty)
        const Text('Select an employee to submit authorization evidence.'),
      if (rows.isEmpty)
        Text(
          _members
              ? 'No employees or open invitations.'
              : 'No organizations on this account.',
        ),
      ...rows,
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (state.page > 1)
            TextButton(
              onPressed: () => controller.load(page: state.page - 1),
              child: const Text('Previous'),
            ),
          if (hasNext)
            TextButton(
              onPressed: () => controller.load(page: state.page + 1),
              child: const Text('Next'),
            ),
        ],
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final provider = organizationsProvider(_key);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    ref.listen(provider.select((value) => value.commandError), (_, message) {
      if (message != null) {
        ScaffoldMessenger.of(
          context,
        ).showAppSnackBar(AppSnackBar.error(content: Text(message)));
      }
    });
    Widget failed() => Center(
      child: AppNotice.error(
        message: 'Could not load records.',
        actionLabel: 'Retry',
        onAction: controller.load,
      ),
    );
    const loading = Center(child: CircularProgressIndicator());
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.organization?.name ?? 'Property-owning organizations',
        ),
      ),
      body: _members
          ? state.members.when(
              loading: () => loading,
              error: (_, _) => failed(),
              data: (page) => _list(
                controller: controller,
                state: state,
                hasNext: page.hasNext,
                rows: [
                  for (final member in page.items)
                    _member(member, controller, state.busy),
                ],
              ),
            )
          : state.organizations.when(
              loading: () => loading,
              error: (_, _) => failed(),
              data: (page) => _list(
                controller: controller,
                state: state,
                hasNext: page.hasNext,
                rows: [for (final item in page.items) _organization(item)],
              ),
            ),
    );
  }
}
