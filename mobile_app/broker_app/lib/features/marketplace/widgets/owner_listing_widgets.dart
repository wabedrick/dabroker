import 'package:broker_app/core/widgets/photo_placeholder.dart';
import 'package:broker_app/core/utils/image_helper.dart';
import 'package:broker_app/features/marketplace/providers/owner_listing_feed.dart';
import 'package:flutter/material.dart';

class OwnerListingList<T> extends StatelessWidget {
  const OwnerListingList({
    super.key,
    required this.state,
    required this.refresh,
    required this.loadMore,
    required this.itemBuilder,
    required this.emptyText,
  });
  final OwnerListingState<T> state;
  final Future<void> Function() refresh, loadMore;
  final Widget Function(BuildContext, T) itemBuilder;
  final String emptyText;
  @override
  Widget build(BuildContext context) {
    if (state.loading && state.items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    return RefreshIndicator(
      onRefresh: refresh,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: state.items.length + 2,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              children: [
                if (state.refreshing) const LinearProgressIndicator(),
                if (state.error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      children: [
                        Text(
                          state.items.isEmpty
                              ? 'Could not load your listings.'
                              : 'Could not update your listings. Your previous results are still here.',
                        ),
                        TextButton.icon(
                          onPressed: state.loadingMore || state.refreshing
                              ? null
                              : state.hasMore
                              ? loadMore
                              : refresh,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                if (state.items.isEmpty && state.error == null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 64),
                    child: Column(
                      children: [
                        const Icon(Icons.home_work_outlined, size: 48),
                        const SizedBox(height: 16),
                        Text(emptyText, textAlign: TextAlign.center),
                      ],
                    ),
                  ),
              ],
            );
          }
          if (index <= state.items.length) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: itemBuilder(context, state.items[index - 1]),
            );
          }
          if (state.loadingMore) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state.hasMore && state.error != null) {
            return Center(
              child: TextButton.icon(
                onPressed: loadMore,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry next page'),
              ),
            );
          }
          if (state.hasMore && state.error == null) {
            return Center(
              child: OutlinedButton.icon(
                onPressed: loadMore,
                icon: const Icon(Icons.expand_more),
                label: const Text('Load more listings'),
              ),
            );
          }
          return const SizedBox.shrink();
        },
      ),
    );
  }
}

class OwnerListingCard extends StatelessWidget {
  const OwnerListingCard({
    super.key,
    required this.title,
    required this.location,
    required this.status,
    required this.available,
    required this.price,
    required this.onOpen,
    required this.actions,
    this.imageUrl,
    this.category,
    this.buttons = const [],
  });
  final String title, location, status, price;
  final bool? available;
  final String? imageUrl, category;
  final VoidCallback onOpen;
  final Widget actions;
  final List<Widget> buttons;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final decodeWidth = (80 * MediaQuery.devicePixelRatioOf(context))
        .round()
        .clamp(128, 512);
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 72,
                      height: 80,
                      child: imageUrl?.isNotEmpty == true
                          ? Image.network(
                              ImageHelper.fixUrl(imageUrl!),
                              fit: BoxFit.cover,
                              cacheWidth: decodeWidth,
                              frameBuilder: photoFrameBuilder,
                              errorBuilder: (_, _, _) =>
                                  const PhotoUnavailable(iconSize: 24),
                            )
                          : const Icon(Icons.home_work_outlined),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          location.isEmpty ? 'Location not set' : location,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: colors.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  actions,
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _Label(
                    text:
                        const {
                          'pending': 'Awaiting review',
                          'approved': 'Approved',
                          'rejected': 'Rejected',
                          'draft': 'Draft',
                        }[status] ??
                        status,
                    error: status == 'rejected',
                  ),
                  _Label(
                    text: available == null
                        ? 'Availability not set'
                        : available!
                        ? 'Available'
                        : 'Unavailable',
                  ),
                  if (category?.isNotEmpty == true) _Label(text: category!),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                price,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(color: colors.primary),
              ),
              if (status == 'pending' || status == 'rejected') ...[
                const SizedBox(height: 8),
                Text(
                  status == 'pending'
                      ? 'This listing is awaiting approval. Owner verification and listing requirements may affect publication.'
                      : 'This listing was not approved. Review its details and owner verification before requesting another review.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  OutlinedButton(
                    onPressed: onOpen,
                    child: const Text('View listing'),
                  ),
                  ...buttons,
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label({required this.text, this.error = false});
  final String text;
  final bool error;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: error ? colors.errorContainer : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: Text(
          text,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: error ? colors.onErrorContainer : colors.onSurface,
          ),
        ),
      ),
    );
  }
}
