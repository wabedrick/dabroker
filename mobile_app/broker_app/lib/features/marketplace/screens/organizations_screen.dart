import 'package:broker_app/features/marketplace/models/listing_organization.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/features/marketplace/screens/marketplace_verification_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
  int _page = 1;
  late Future<Map<String, dynamic>> _result;
  bool _saving = false;
  bool get _members => widget.organization != null;
  String get _path => _members
      ? '/marketplace/organizations/${widget.organization!.id}/members'
      : '/marketplace/organizations';

  @override
  void initState() {
    super.initState();
    _result = _load();
  }

  Future<Map<String, dynamic>> _load() async {
    final response = await ref
        .read(dioClientProvider)
        .dio
        .get<Map<String, dynamic>>(_path, queryParameters: {'page': _page});
    return response.data!;
  }

  void _reload(int page) => setState(() {
    _page = page;
    _result = _load();
  });

  Future<void> _save(Future<void> Function() action) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await action();
      if (mounted) _reload(1);
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showAppSnackBar(
          AppSnackBar.error(
            content: Text(ApiErrorHandler.getErrorMessage(error)),
          ),
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _add() async {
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
    final id = int.tryParse(value);
    if (_members && (id == null || id < 1)) {
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.warning(
          content: const Text('Enter a valid employee account ID.'),
        ),
      );
      return;
    }
    await _save(() async {
      await ref
          .read(dioClientProvider)
          .dio
          .post(
            _path,
            data: _members ? {'user_id': id} : {'legal_name': value},
          );
    });
  }

  Future<void> _revoke(Map item) async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Revoke access for ${item['name']}?'),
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
    await _save(() async {
      await ref.read(dioClientProvider).dio.delete('$_path/${item['user_id']}');
    });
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

  Widget _row(Map item) {
    if (_members) {
      return ListTile(
        title: Text(item['name'] as String),
        subtitle: Text('Account ${item['user_id']}'),
        onTap: () => _verify(
          'authorization',
          widget.organization!.id,
          item['user_id'] as int,
        ),
        trailing: IconButton(
          icon: const Icon(Icons.person_remove_outlined),
          tooltip: 'Revoke access',
          onPressed: _saving ? null : () => _revoke(item),
        ),
      );
    }
    final organization = (
      id: item['id'] as String,
      name: item['legal_name'] as String,
    );
    final eligible =
        item['can_list'] == true &&
        (!widget.representativeOnly || item['is_representative'] == true);
    if (widget.selectOwner) {
      return ListTile(
        title: Text(organization.name),
        enabled: eligible,
        subtitle: eligible
            ? null
            : const Text('Verification or employee authorization required'),
        onTap: () => Navigator.pop(context, organization),
      );
    }
    return ExpansionTile(
      title: Text(organization.name),
      subtitle: Text(
        eligible ? 'Authorized to list' : 'Listing authorization pending',
      ),
      children: [
        if (item['is_representative'] == true) ...[
          ListTile(
            title: const Text('Verify organization'),
            onTap: () => _verify('organization', organization.id),
          ),
          ListTile(
            title: const Text('Manage employees'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => OrganizationsScreen(organization: organization),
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.organization?.name ?? 'Property-owning organizations'),
    ),
    body: FutureBuilder<Map<String, dynamic>>(
      future: _result,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done)
          return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError)
          return Center(
            child: AppNotice.error(
              message: "Could not load records.",
              actionLabel: 'Retry',
              onAction: () => _reload(_page),
            ),
          );
        final rows = snapshot.requireData['data'] as List;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (!widget.selectOwner)
              OutlinedButton(
                onPressed: _saving ? null : _add,
                child: Text(
                  _members ? 'Add employee' : 'Register organization',
                ),
              ),
            if (_members && rows.isNotEmpty)
              const Text(
                'Select an employee to submit authorization evidence.',
              ),
            if (rows.isEmpty)
              Text(
                _members
                    ? 'No active employees.'
                    : 'No organizations on this account.',
              ),
            for (final item in rows) _row(item as Map),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (_page > 1)
                  TextButton(
                    onPressed: () => _reload(_page - 1),
                    child: const Text('Previous'),
                  ),
                if (snapshot.requireData['next_page_url'] != null)
                  TextButton(
                    onPressed: () => _reload(_page + 1),
                    child: const Text('Next'),
                  ),
              ],
            ),
          ],
        );
      },
    ),
  );
}
