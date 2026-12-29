import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/widgets/legal_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/safety_providers.dart';

/// Lets requests that need agreement to the terms ask for it, wherever the
/// person is in the app.
class PolicyAgreementHost extends ConsumerStatefulWidget {
  const PolicyAgreementHost({
    super.key,
    required this.navigatorKey,
    required this.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  ConsumerState<PolicyAgreementHost> createState() =>
      _PolicyAgreementHostState();
}

class _PolicyAgreementHostState extends ConsumerState<PolicyAgreementHost> {
  late final _prompt = ref.read(policyPromptProvider);

  @override
  void initState() {
    super.initState();
    _prompt.handler = _ask;
  }

  @override
  void dispose() {
    _prompt.handler = null;
    super.dispose();
  }

  Future<bool> _ask() async {
    final context = widget.navigatorKey.currentContext;
    if (context == null) return false;
    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) => const PolicyAgreementDialog(),
        ) ??
        false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Explains the rules for posting and records agreement. Pops true once the
/// server has it.
class PolicyAgreementDialog extends ConsumerStatefulWidget {
  const PolicyAgreementDialog({super.key});

  @override
  ConsumerState<PolicyAgreementDialog> createState() =>
      _PolicyAgreementDialogState();
}

class _PolicyAgreementDialogState extends ConsumerState<PolicyAgreementDialog> {
  String? _error;

  Future<void> _agree() async {
    setState(() => _error = null);
    final result = await ref
        .read(safetyActionsProvider.notifier)
        .acceptPolicies();
    if (!mounted) return;
    if (result.done) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _error = result.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(safetyActionsProvider);
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        title: const Text('Before you post'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Everyone who lists, messages or reviews on DaBroker agrees to '
              'the same rules. Fraud, misleading listings, harassment, hate, '
              'sexual or violent content and spam are not allowed. We remove '
              'them and may close the account.',
            ),
            const SizedBox(height: 8),
            const LegalLinksRow(),
            if (_error case final error?) AppNotice.error(message: error),
          ],
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.of(context).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: busy ? null : _agree,
            child: Text(busy ? 'Saving…' : 'I agree'),
          ),
        ],
      ),
    );
  }
}
