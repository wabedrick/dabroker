import 'package:broker_app/features/marketplace/models/listing_organization.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/features/marketplace/screens/marketplace_verification_screen.dart';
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
        title: Text(_members ? 'Add employee' : 'Register organization'),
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
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (!mounted || value == null || value.isEmpty) return;
    final outcome = await controller.add(value);
    if (outcome == AddOutcome.invalid && _members && mounted) {
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.warning(
          content: const Text('Enter a valid employee account ID.'),
        ),
      );
    }
  }

  Future<void> _revoke(
    OrganizationsController controller,
    OrganizationMember member,
  ) async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Revoke access for ${member.name}?'),
        content: const Text(
          'This employee will lose access to the organization’s listings.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Revoke access'),
          ),
        ],
      ),
    );
    if (!mounted || remove != true) return;
    await controller.revoke(member);
  }

  void _verify(String kind, String subject, [int? employeeId]) =>
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => MarketplaceVerificationScreen(
            kind: kind,
            subject: subject,
            employeeId: employeeId,
          ),
        ),
      );

  Widget _member(
    OrganizationMember member,
    OrganizationsController controller,
    bool busy,
  ) => ListTile(
    title: Text(member.name),
    subtitle: Text('Account ${member.userId}'),
    onTap: () =>
        _verify('authorization', widget.organization!.id, member.userId),
    trailing: IconButton(
      icon: const Icon(Icons.person_remove_outlined),
      tooltip: 'Revoke access',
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
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => OrganizationsScreen(
                  organization: organization.asListingOwner,
                ),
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
      if (!widget.selectOwner)
        OutlinedButton(
          onPressed: state.busy ? null : () => _add(controller),
          child: Text(_members ? 'Add employee' : 'Register organization'),
        ),
      if (_members && rows.isNotEmpty)
        const Text('Select an employee to submit authorization evidence.'),
      if (rows.isEmpty)
        Text(
          _members
              ? 'No active employees.'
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
