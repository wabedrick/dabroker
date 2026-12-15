import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/subscription_providers.dart';

class ListingSelectionScreen extends ConsumerStatefulWidget {
  const ListingSelectionScreen({
    super.key,
    required this.country,
    this.organization,
  });
  final String country;
  final String? organization;
  @override
  ConsumerState<ListingSelectionScreen> createState() =>
      _ListingSelectionState();
}

class _ListingSelectionState extends ConsumerState<ListingSelectionScreen> {
  final _route = Object();
  ListingSelectionKey get _key => (
    route: _route,
    country: widget.country,
    organization: widget.organization,
  );

  Future<void> _save() async {
    final controller = ref.read(listingSelectionProvider(_key).notifier);
    if (!ref.read(listingSelectionProvider(_key)).canSave) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Update active listings?'),
        content: const Text(
          'Only selected listings will remain available. Other property records are preserved as unavailable.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Back'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save selection'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || !controller.mounted) return;
    final saved = await controller.save();
    if (saved && mounted && controller.mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final provider = listingSelectionProvider(_key);
    final state = ref.watch(provider);
    ref.listen(provider.select((value) => value.commandError), (_, message) {
      if (message != null) {
        ScaffoldMessenger.of(
          context,
        ).showAppSnackBar(AppSnackBar.error(content: Text(message)));
      }
    });
    return Scaffold(
      appBar: AppBar(title: const Text('Choose active listings')),
      body: state.result.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: AppNotice.error(
            message: 'Could not load listings.',
            actionLabel: 'Retry',
            onAction: () => ref.read(provider.notifier).load(),
          ),
        ),
        data: (options) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Selected ${state.selected.length} · current limit ${options.limit ?? "not configured"}',
            ),
            if (options.listings.isEmpty)
              const Text('No approved personal listings in this market.'),
            for (final item in options.listings)
              CheckboxListTile(
                title: Text(item.title),
                value: state.selected.contains(item.id),
                onChanged: state.busy || state.saved
                    ? null
                    : (value) => ref
                          .read(provider.notifier)
                          .select(item.id, value == true),
              ),
            FilledButton(
              onPressed: state.canSave ? _save : null,
              child: const Text('Review selection'),
            ),
            if (state.busy) const LinearProgressIndicator(),
          ],
        ),
      ),
    );
  }
}
