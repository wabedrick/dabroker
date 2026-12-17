import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/widgets/marketplace_status_view.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/lodging_list_provider.dart';

final _lodgingByIdProvider = FutureProvider.autoDispose.family<Lodging, String>(
  (ref, id) => ref.watch(lodgingRepositoryProvider).fetchLodgingDetail(id),
);

/// Gives [builder] a lodging for routes that carry only its ID (links).
/// [initial] is used directly when the caller already has the lodging.
class LodgingRecordLoader extends ConsumerWidget {
  const LodgingRecordLoader({
    super.key,
    required this.lodgingId,
    required this.builder,
    this.initial,
    this.title = 'Lodging',
  });
  final String lodgingId;
  final Lodging? initial;
  final String title;
  final Widget Function(Lodging lodging) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final known = initial;
    if (known != null) return builder(known);
    return ref
        .watch(_lodgingByIdProvider(lodgingId))
        .when(
          data: builder,
          loading: () => Scaffold(
            appBar: AppBar(title: Text(title)),
            body: const Center(child: CircularProgressIndicator()),
          ),
          error: (_, _) => Scaffold(
            appBar: AppBar(title: Text(title)),
            body: MarketplaceStatusView(
              tone: FeedbackTone.error,
              icon: Icons.cloud_off_outlined,
              title: 'Could not open this lodging',
              message: 'Check your connection and try again.',
              onRetry: () => ref.invalidate(_lodgingByIdProvider(lodgingId)),
            ),
          ),
        );
  }
}
