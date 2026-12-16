import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/admin_review_controller.dart';
import '../providers/admin_review_providers.dart';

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
  final _route = Object();
  final _reason = TextEditingController();
  bool _confirmed = false, _location = false;

  InPersonKey get _key => (
    route: _route,
    target: widget.lodgingId != null
        ? (lodging: true, id: widget.lodgingId!)
        : (lodging: false, id: widget.propertyId!),
  );

  bool get _ready => InPersonVerificationController.ready(
    target: _key.target,
    reason: _reason.text,
    identityConfirmed: _confirmed,
    locationConfirmed: _location,
  );

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final verified = await ref
        .read(inPersonVerificationProvider(_key).notifier)
        .verify(
          reason: _reason.text,
          identityConfirmed: _confirmed,
          locationConfirmed: _location,
        );
    if (verified && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(inPersonVerificationProvider(_key));
    final busy = state.busy;
    return PopScope(
      canPop: !busy,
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
                enabled: !busy,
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
                onChanged: busy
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
                  onChanged: busy
                      ? null
                      : (value) => setState(() => _location = value ?? false),
                ),
              if (state.error != null) AppNotice.error(message: state.error!),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: busy || !_ready ? null : _verify,
            child: Text(busy ? 'Verifying…' : 'Confirm verification'),
          ),
        ],
      ),
    );
  }
}
