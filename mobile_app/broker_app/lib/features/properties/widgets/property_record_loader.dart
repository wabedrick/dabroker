import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/widgets/marketplace_status_view.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/property_list_provider.dart';

final _propertyByIdProvider = FutureProvider.autoDispose
    .family<Property, String>(
      (ref, id) =>
          ref.watch(propertyRepositoryProvider).fetchPropertyDetail(id),
    );

/// Gives [builder] a property for routes that carry only its ID (links).
/// [initial] is used directly when the caller already has the property.
class PropertyRecordLoader extends ConsumerWidget {
  const PropertyRecordLoader({
    super.key,
    required this.propertyId,
    required this.builder,
    this.initial,
    this.title = 'Property',
  });
  final String propertyId;
  final Property? initial;
  final String title;
  final Widget Function(Property property) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final known = initial;
    if (known != null) return builder(known);
    return ref
        .watch(_propertyByIdProvider(propertyId))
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
              title: 'Could not open this property',
              message: 'Check your connection and try again.',
              onRetry: () => ref.invalidate(_propertyByIdProvider(propertyId)),
            ),
          ),
        );
  }
}
