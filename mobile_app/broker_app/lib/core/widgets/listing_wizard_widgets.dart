import 'package:broker_app/core/validation/field_scope.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:flutter/material.dart';

/// Keeps text edits outside the wizard's rebuild scope while protecting drafts.
class ListingDraftGuard extends StatefulWidget {
  const ListingDraftGuard({
    super.key,
    required this.changes,
    required this.hasChanges,
    required this.isSaving,
    required this.child,
    this.onPreviousStep,
    this.discardNotice,
  });
  final Listenable changes;
  final bool Function() hasChanges;
  final bool isSaving;
  final VoidCallback? onPreviousStep;
  final String? discardNotice;
  final Widget child;

  @override
  State<ListingDraftGuard> createState() => _ListingDraftGuardState();
}

class _ListingDraftGuardState extends State<ListingDraftGuard> {
  bool _asking = false, _allowExit = false;

  Future<void> _back() async {
    if (_asking) return;
    if (widget.isSaving) {
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.info(
          content: const Text('Please wait for your listing to finish saving.'),
        ),
      );
      return;
    }
    if (widget.onPreviousStep != null) {
      widget.onPreviousStep!();
      return;
    }
    _asking = true;
    try {
      final discard =
          !widget.hasChanges() ||
          await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Leave this listing?'),
                  content: Text(
                    widget.discardNotice ??
                        'Your changes have not been saved. Keep editing to continue working on this listing.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Keep editing'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Discard changes'),
                    ),
                  ],
                ),
              ) ==
              true;
      if (!mounted || !discard) return;
      setState(() => _allowExit = true);
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) Navigator.of(context).pop();
    } finally {
      _asking = false;
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.changes,
    child: widget.child,
    builder: (_, child) => PopScope(
      canPop:
          _allowExit ||
          (!widget.isSaving &&
              widget.onPreviousStep == null &&
              !widget.hasChanges()),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: child!,
    ),
  );
}

class ListingWizardFooter extends StatelessWidget {
  const ListingWizardFooter({
    super.key,
    required this.step,
    required this.steps,
    required this.label,
    required this.onContinue,
    required this.isSaving,
    this.onBack,
    this.isEditing = false,
  });
  final int step, steps;
  final String label;
  final VoidCallback? onContinue, onBack;
  final bool isSaving, isEditing;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .35,
      ),
      child: SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$label · Step ${step + 1} of $steps',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (step > 0) ...[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onBack,
                      child: const Text('Back'),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: FilledButton(
                    onPressed: onContinue,
                    child: isSaving
                        ? const Text('Saving…')
                        : Text(
                            step == steps - 1
                                ? (isEditing ? 'Update' : 'Publish')
                                : 'Next',
                          ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> revealListingError(GlobalKey<FieldScopeState> key) async {
  await WidgetsBinding.instance.endOfFrame;
  final context = key.currentContext;
  if (context == null || !context.mounted) return;
  BuildContext? invalid;
  void visit(Element element) {
    if (invalid != null) return;
    if (element is StatefulElement &&
        element.state is FormFieldState &&
        (element.state as FormFieldState).hasError) {
      invalid = element;
    } else {
      element.visitChildren(visit);
    }
  }

  (context as Element).visitChildren(visit);
  if (invalid != null) {
    await Scrollable.ensureVisible(
      invalid!,
      alignment: .15,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 200),
    );
  }
}
