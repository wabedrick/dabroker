import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/providers/location_provider.dart';
import 'package:broker_app/core/widgets/app_error_view.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models/property_browse_filters.dart';
import '../providers/property_list_provider.dart';
import 'property_card.dart';
import 'property_card_skeleton.dart';

/// The browse results: skeletons, errors, empty states, then the cards with
/// a footer loader or error while more pages load.
class PropertyFeedSliver extends ConsumerWidget {
  const PropertyFeedSliver({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(propertyListProvider);
    if (state.isRefreshing && state.items.isEmpty) {
      return const _PropertyFeedSkeletonSliver();
    }

    if (state.error != null && state.items.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: AppErrorView(
          error: state.error!,
          onRetry: () => ref
              .read(propertyListProvider.notifier)
              .refresh(params: ref.read(propertyListProvider).params),
        ),
      );
    }

    if (!state.isRefreshing && state.items.isEmpty) {
      if (state.params.latitude != null) {
        return SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.location_off_outlined,
                  size: 64,
                  color: Theme.of(context).colorScheme.primary.withAlpha(150),
                ),
                const SizedBox(height: 16),
                Text(
                  'No properties near you',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Try adjusting the search radius\nor viewing all properties.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  onPressed: () {
                    ref
                        .read(propertyListProvider.notifier)
                        .updateFilters(state.params.withoutPlace());
                    ref.read(locationProvider.notifier).clearLocation();
                  },
                  icon: const Icon(Icons.clear),
                  label: const Text('Clear Location Filter'),
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }

      return SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.home_work_outlined,
                size: 64,
                color: Theme.of(context).disabledColor,
              ),
              const SizedBox(height: 16),
              Text(
                'No properties found',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Theme.of(context).disabledColor,
                ),
              ),
              if (state.params.category != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Try changing your filters',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).disabledColor,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final showLoader = state.isLoading;
    final showInlineError = state.error != null && state.items.isNotEmpty;
    final extraCount = (showLoader ? 1 : 0) + (showInlineError ? 1 : 0);
    final indexById = {
      for (var index = 0; index < state.items.length; index++)
        state.items[index].id: index,
    };

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 104),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            if (index >= state.items.length) {
              final extraIndex = index - state.items.length;
              if (showInlineError && extraIndex == 0) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: _InlineError(message: state.error!),
                );
              }

              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              );
            }

            final property = state.items[index];
            return Padding(
              key: ValueKey(property.id),
              padding: const EdgeInsets.only(bottom: 16),
              child: PropertyCard(
                property: property,
                onTap: () {
                  context.push(
                    AppRoutes.property(property.id),
                    extra: property,
                  );
                },
              ),
            );
          },
          childCount: state.items.length + extraCount,
          findChildIndexCallback: (key) =>
              key is ValueKey<String> ? indexById[key.value] : null,
        ),
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => AppNotice.error(message: message);
}

class _PropertyFeedSkeletonSliver extends StatelessWidget {
  const _PropertyFeedSkeletonSliver();

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: const EdgeInsets.all(16),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate((_, index) {
          return const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: PropertyCardSkeleton(),
          );
        }, childCount: 4),
      ),
    );
  }
}
