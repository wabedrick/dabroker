import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/auth/auth_repository.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/account_deletion_provider.dart';

/// Explains what deleting the account does, confirms it and deletes it.
class DeleteAccountScreen extends ConsumerWidget {
  const DeleteAccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(accountDeletionProvider.select((s) => s.deleting));
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Delete account')),
        body: ref
            .watch(accountDeletionStatusProvider)
            .when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('$error', textAlign: TextAlign.center),
                      TextButton(
                        onPressed: () =>
                            ref.invalidate(accountDeletionStatusProvider),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (status) => _DeleteAccountForm(status: status),
            ),
      ),
    );
  }
}

class _DeleteAccountForm extends ConsumerStatefulWidget {
  const _DeleteAccountForm({required this.status});

  final AccountDeletionStatus status;

  @override
  ConsumerState<_DeleteAccountForm> createState() => _DeleteAccountFormState();
}

class _DeleteAccountFormState extends ConsumerState<_DeleteAccountForm> {
  final _password = TextEditingController();
  bool _understood = false;
  bool _obscure = true;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    FocusScope.of(context).unfocus();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete your account for good?'),
        content: const Text("This can't be undone."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep my account'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final outcome = await ref
        .read(accountDeletionProvider.notifier)
        .delete(_password.text);
    if (outcome == DeletionOutcome.deleted) {
      messenger.showAppSnackBar(
        AppSnackBar.success(
          content: const Text('Your account has been deleted.'),
        ),
      );
      if (mounted) replaceStackWith(context, AppRoutes.welcome);
    } else if (outcome == DeletionOutcome.refused && mounted) {
      // Something may have changed since the page opened.
      ref.invalidate(accountDeletionStatusProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(accountDeletionProvider);
    final status = widget.status;
    final theme = Theme.of(context);
    Widget section(String title, List<String> items) => Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: theme.textTheme.titleMedium),
          ),
          const SizedBox(height: 8),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('•  '),
                  Expanded(child: Text(item)),
                ],
              ),
            ),
        ],
      ),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        section('What is deleted', const [
          'Your name, email, phone number, photo and password',
          'Your listings and their photos',
          'Your identity and ownership documents',
          'Your messages, reviews and saved listings',
          'Your sign-in on every device',
        ]),
        section('What we must keep', [
          'Bookings, payments, refunds, payouts and auction bids, for '
              '${status.retentionYears} years, under "Deleted user"',
          'Our decisions on reports about breaking the rules',
        ]),
        section('Before you go', const [
          'Unpaid bookings are cancelled.',
          "You can't get the account back.",
        ]),
        if (!status.canDelete)
          AppNotice.warning(
            message:
                "Your account can't be deleted yet:\n"
                '${status.blockers.map((reason) => '• $reason').join('\n')}',
          )
        else ...[
          CheckboxListTile(
            value: _understood,
            onChanged: state.deleting
                ? null
                : (value) => setState(() => _understood = value ?? false),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text(
              'I understand that my account and data are deleted for good.',
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _password,
            readOnly: state.deleting,
            obscureText: _obscure,
            autofillHints: const [AutofillHints.password],
            decoration: InputDecoration(
              labelText: 'Your password',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                tooltip: _obscure ? 'Show password' : 'Hide password',
                icon: Icon(
                  _obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
          if (state.error case final error?)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: AppNotice.error(message: error),
            ),
          const SizedBox(height: 20),
          ValueListenableBuilder(
            valueListenable: _password,
            builder: (context, password, _) => FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.error,
                foregroundColor: theme.colorScheme.onError,
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed:
                  _understood && password.text.isNotEmpty && !state.deleting
                  ? _delete
                  : null,
              child: state.deleting
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Delete my account'),
            ),
          ),
        ],
      ],
    );
  }
}
