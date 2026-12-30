import 'package:broker_app/core/providers/app_features_provider.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shows [child] only while plans and promotions are switched on, so a saved
/// link cannot open them either.
class DigitalPurchasesGate extends ConsumerWidget {
  const DigitalPurchasesGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final features = ref.watch(appFeaturesProvider);
    if (features.valueOrNull?.digitalPurchases == true) return child;
    return Scaffold(
      appBar: AppBar(title: const Text('Plans and promotions')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: features.when(
            skipLoadingOnRefresh: false,
            loading: () => const CircularProgressIndicator(),
            error: (_, _) => AppNotice.error(
              message: 'Could not check whether this is available.',
              actionLabel: 'Retry',
              onAction: () => ref.invalidate(appFeaturesProvider),
            ),
            data: (_) => const AppNotice(
              message:
                  'Plans and promotions are not available. Listing your property and contacting people stay free.',
            ),
          ),
        ),
      ),
    );
  }
}
