import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/auth/screens/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/saved_listing_providers.dart';

class SavedListingButton extends ConsumerWidget {
  const SavedListingButton({
    super.key,
    required this.kind,
    required this.id,
    this.initialValue = false,
  });
  final String kind, id;
  final bool initialValue;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (kind: kind, id: id);
    final state = ref.watch(savedListingProvider(key));
    final saved = state.saved ?? initialValue;
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface.withValues(alpha: .96),
      shape: const CircleBorder(),
      child: IconButton(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        tooltip: saved ? 'Remove saved listing' : 'Save listing',
        isSelected: saved,
        onPressed: state.busy
            ? null
            : () async {
                final userId = ref.read(authStateProvider).user?.id;
                if (userId == null) {
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const LoginScreen(),
                    ),
                  );
                  return;
                }
                try {
                  final result = await ref
                      .read(savedListingProvider(key).notifier)
                      .toggle(initialValue);
                  if (!context.mounted ||
                      ref.read(authStateProvider).user?.id != userId) {
                    return;
                  }
                  ScaffoldMessenger.of(context).showAppSnackBar(
                    AppSnackBar.success(
                      content: Text(
                        result
                            ? "Listing saved."
                            : "Listing removed from saved listings.",
                      ),
                    ),
                  );
                } catch (_) {
                  if (context.mounted &&
                      ref.read(authStateProvider).user?.id == userId) {
                    ScaffoldMessenger.of(context).showAppSnackBar(
                      AppSnackBar.error(
                        content: const Text(
                          'Could not update saved listings. Please retry.',
                        ),
                      ),
                    );
                  }
                }
              },
        icon: state.busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(
                saved ? Icons.favorite : Icons.favorite_border,
                color: saved ? colors.primary : colors.onSurface,
              ),
      ),
    );
  }
}
