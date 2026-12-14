import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class InPersonOwnerReview extends StatelessWidget {
  const InPersonOwnerReview({
    super.key,
    required this.propertyId,
    required this.ownerName,
    required this.onVerified,
  }) : lodgingId = null;
  const InPersonOwnerReview.lodging({
    super.key,
    required this.lodgingId,
    required this.ownerName,
    required this.onVerified,
  }) : propertyId = null;
  final String? propertyId, lodgingId;
  final String ownerName;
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
          Text(
            lodgingId != null
                ? 'Confirm the host’s identity, their ownership of this lodging and its location after an in-person review. Your statement is recorded even when uploaded documents are incomplete.'
                : 'Verify an owner you have reviewed in person, even when identity documents are incomplete. Your confirmation and reason are recorded.',
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            icon: const Icon(Icons.verified_user_outlined),
            label: Text(
              lodgingId != null
                  ? 'Verify lodging in person'
                  : 'Verify owner in person',
            ),
            onPressed: () async {
              final verified = await showDialog<bool>(
                context: context,
                barrierDismissible: false,
                builder: (_) => _InPersonDialog(
                  propertyId: propertyId,
                  lodgingId: lodgingId,
                  ownerName: ownerName,
                ),
              );
              if (verified == true && context.mounted) {
                onVerified();
                ScaffoldMessenger.of(context).showAppSnackBar(
                  AppSnackBar.success(
                    content: Text(
                      lodgingId != null
                          ? 'Lodging verification recorded. Review any remaining requirements before approval.'
                          : 'Owner verified in person.',
                    ),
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
  const _InPersonDialog({
    required this.propertyId,
    required this.ownerName,
    this.lodgingId,
  });
  final String? propertyId, lodgingId;
  final String ownerName;
  @override
  ConsumerState<_InPersonDialog> createState() => _InPersonDialogState();
}

class _InPersonDialogState extends ConsumerState<_InPersonDialog> {
  final _reason = TextEditingController();
  bool _confirmed = false, _location = false, _busy = false;
  String? _error;
  int? _reviewerId;

  @override
  void initState() {
    super.initState();
    _reviewerId = ref.read(authStateProvider).user?.id;
  }

  bool get _sameReviewer {
    final user = ref.read(authStateProvider).user;
    return user?.id == _reviewerId &&
        user?.roles.contains('super_admin') == true;
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (!_sameReviewer) {
      setState(
        () => _error =
            'Your account changed. Close this review and open it again.',
      );
      return;
    }
    if (_busy ||
        !_confirmed ||
        (widget.lodgingId != null && !_location) ||
        _reason.text.trim().length < 10) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(dioClientProvider)
          .dio
          .post(
            widget.lodgingId != null
                ? '/admin/marketplace/lodgings/${widget.lodgingId}/verify-in-person'
                : '/admin/marketplace/properties/${widget.propertyId}/verify-owner-in-person',
            data: {
              'reason': _reason.text.trim(),
              'in_person_confirmed': true,
              if (widget.lodgingId != null) 'location_confirmed': _location,
            },
          );
      if (mounted) {
        if (_sameReviewer) {
          Navigator.pop(context, true);
        } else {
          setState(() {
            _busy = false;
            _error =
                'Your account changed. Close this review and open it again.';
          });
        }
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
      title: Text(
        widget.lodgingId != null
            ? 'Verify lodging in person'
            : 'Verify owner in person',
      ),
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
            Text(
              widget.lodgingId != null
                  ? 'This records host identity and lodging ownership/location verification without requiring uploaded documents. It does not publish the lodging. Host email and organization checks still apply.'
                  : 'This verifies the owner account without requiring uploaded identity documents. Email checks, listing allowances and organization requirements still apply.',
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
            if (widget.lodgingId != null)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _location,
                title: const Text(
                  'I visited this lodging and confirm this host owns it and its listed location is correct.',
                ),
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _location = value ?? false),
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
          onPressed:
              _busy ||
                  !_confirmed ||
                  (widget.lodgingId != null && !_location) ||
                  _reason.text.trim().length < 10
              ? null
              : _verify,
          child: Text(_busy ? 'Verifying…' : 'Confirm verification'),
        ),
      ],
    ),
  );
}
