import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class InPersonOwnerReview extends StatelessWidget {
  const InPersonOwnerReview({
    super.key,
    required this.propertyId,
    required this.ownerName,
    required this.onVerified,
  });
  final String propertyId, ownerName;
  final VoidCallback onVerified;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 16),
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.admin_panel_settings_outlined,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Super admin review',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Verify an owner you have reviewed in person, even when identity documents are incomplete. Your confirmation and reason are recorded.',
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            icon: const Icon(Icons.verified_user_outlined),
            label: const Text('Verify owner in person'),
            onPressed: () async {
              final verified = await showDialog<bool>(
                context: context,
                barrierDismissible: false,
                builder: (_) => _InPersonDialog(
                  propertyId: propertyId,
                  ownerName: ownerName,
                ),
              );
              if (verified == true && context.mounted) {
                onVerified();
                ScaffoldMessenger.of(context).showAppSnackBar(
                  AppSnackBar.success(
                    content: const Text("Owner verified in person."),
                  ),
                );
              }
            },
          ),
        ],
      ),
    ),
  );
}

class _InPersonDialog extends ConsumerStatefulWidget {
  const _InPersonDialog({required this.propertyId, required this.ownerName});
  final String propertyId, ownerName;
  @override
  ConsumerState<_InPersonDialog> createState() => _InPersonDialogState();
}

class _InPersonDialogState extends ConsumerState<_InPersonDialog> {
  final _reason = TextEditingController();
  bool _confirmed = false, _busy = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_busy || !_confirmed || _reason.text.trim().length < 10) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(dioClientProvider)
          .dio
          .post(
            '/admin/marketplace/properties/${widget.propertyId}/verify-owner-in-person',
            data: {'reason': _reason.text.trim(), 'in_person_confirmed': true},
          );
      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = ApiErrorHandler.getErrorMessage(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: const Text('Verify owner in person'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.ownerName,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            const Text(
              'This verifies the owner account without requiring uploaded identity documents. Email checks, listing allowances and organization requirements still apply.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _reason,
              enabled: !_busy,
              minLines: 3,
              maxLines: 5,
              maxLength: 1000,
              decoration: const InputDecoration(
                labelText: 'Review reason',
                hintText:
                    'Describe your in-person review (at least 10 characters).',
              ),
              onChanged: (_) => setState(() {}),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _confirmed,
              title: const Text(
                'I reviewed this owner in person and confirm their identity.',
              ),
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _confirmed = value ?? false),
            ),
            if (_error != null) AppNotice.error(message: _error!),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy || !_confirmed || _reason.text.trim().length < 10
              ? null
              : _verify,
          child: Text(_busy ? 'Verifying…' : 'Confirm verification'),
        ),
      ],
    ),
  );
}
