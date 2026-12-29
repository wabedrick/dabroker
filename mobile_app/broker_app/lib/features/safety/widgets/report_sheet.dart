import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models/report_subject.dart';
import '../providers/safety_providers.dart';

/// False, offering sign-in, when nobody is signed in.
bool _signedIn(BuildContext context, WidgetRef ref, String reason) {
  if (ref.read(authStateProvider).user != null) return true;
  final router = GoRouter.maybeOf(context);
  ScaffoldMessenger.of(context).showAppSnackBar(
    AppSnackBar.info(
      content: Text(reason),
      action: router == null
          ? null
          : SnackBarAction(
              label: 'Sign in',
              onPressed: () => router.push(AppRoutes.login),
            ),
    ),
  );
  return false;
}

/// Asks why [subject] should be reviewed and sends the report.
Future<void> reportContent(
  BuildContext context,
  WidgetRef ref,
  ReportSubject subject,
) async {
  if (!_signedIn(context, ref, 'Sign in to report this ${subject.label}.')) {
    return;
  }
  final messenger = ScaffoldMessenger.of(context);
  final message = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ReportSheet(subject: subject),
  );
  if (message != null) {
    messenger.showAppSnackBar(AppSnackBar.success(content: Text(message)));
  }
}

/// Confirms and blocks someone. True once they are blocked.
Future<bool> blockPerson(
  BuildContext context,
  WidgetRef ref, {
  required int userId,
  required String name,
}) async {
  if (!_signedIn(context, ref, 'Sign in to block $name.')) return false;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Block $name?'),
      content: const Text(
        "You won't be able to message each other, make new bookings with "
        "each other or see each other's listings. They are not told. You can "
        'undo this in Profile, under Blocked people.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Block'),
        ),
      ],
    ),
  );
  if (confirmed != true) return false;
  // Keeps the command alive while it runs: no widget is watching it.
  final running = container.listen(safetyActionsProvider, (_, _) {});
  try {
    final result = await container
        .read(safetyActionsProvider.notifier)
        .block(userId, name);
    messenger.showAppSnackBar(
      result.done
          ? AppSnackBar.success(content: Text(result.message))
          : AppSnackBar.error(content: Text(result.message)),
    );
    return result.done;
  } finally {
    running.close();
  }
}

class _ReportSheet extends ConsumerStatefulWidget {
  const _ReportSheet({required this.subject});
  final ReportSubject subject;

  @override
  ConsumerState<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends ConsumerState<_ReportSheet> {
  static const _maxDetails = 1500;
  final _details = TextEditingController();
  ReportReason? _reason;
  String? _error;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final reason = _reason!;
    setState(() => _error = null);
    final result = await ref
        .read(safetyActionsProvider.notifier)
        .report(widget.subject, reason, details: _details.text);
    if (!mounted) return;
    if (result.done) {
      Navigator.of(context).pop(result.message);
    } else {
      setState(() => _error = result.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(safetyActionsProvider);
    final theme = Theme.of(context);
    return PopScope(
      canPop: !busy,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          24,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Report this ${widget.subject.label}',
                style: theme.textTheme.headlineSmall,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Our team reviews every report. The person is not told who '
              'reported them.',
            ),
            const SizedBox(height: 8),
            RadioGroup<ReportReason>(
              groupValue: _reason,
              onChanged: (value) {
                if (!busy) setState(() => _reason = value);
              },
              child: Column(
                children: [
                  for (final reason in ReportReason.values)
                    RadioListTile<ReportReason>(
                      value: reason,
                      contentPadding: EdgeInsets.zero,
                      title: Text(reason.label),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _details,
              readOnly: busy,
              maxLength: _maxDetails,
              minLines: 2,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: _reason?.needsDetails == true
                    ? 'What is wrong?'
                    : 'Details (optional)',
                alignLabelWithHint: true,
              ),
            ),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: AppNotice.error(message: error),
              ),
            const SizedBox(height: 16),
            ValueListenableBuilder(
              valueListenable: _details,
              builder: (context, details, _) {
                final reason = _reason;
                final ready =
                    reason != null &&
                    (!reason.needsDetails || details.text.trim().isNotEmpty);
                return FilledButton(
                  onPressed: ready && !busy ? _send : null,
                  child: busy
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Send report'),
                );
              },
            ),
            TextButton(
              onPressed: busy ? null : () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}
