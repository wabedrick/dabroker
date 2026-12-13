import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/inquiries/models/inquiry_page.dart';
import 'package:broker_app/features/inquiries/providers/owner_inquiry_provider.dart';
import 'package:broker_app/features/inquiries/screens/chat_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class OwnerInquiryListScreen extends ConsumerWidget {
  const OwnerInquiryListScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(authStateProvider.select((s) => s.user?.id));
    if (userId == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Inquiries & messages')),
        body: const Center(child: Text('Sign in to view your conversations.')),
      );
    }
    final state = ref.watch(ownerInquiryListProvider);
    final notifier = ref.read(ownerInquiryListProvider.notifier);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Inquiries & messages'),
        actions: [
          IconButton(
            tooltip: 'Refresh conversations',
            onPressed: state.loading || state.refreshing
                ? null
                : notifier.loadInquiries,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: state.loading && state.items.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: notifier.loadInquiries,
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                itemCount: state.items.length + 2,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Column(
                      children: [
                        if (state.refreshing) const LinearProgressIndicator(),
                        if (state.failed)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Column(
                              children: [
                                Text(
                                  state.items.isEmpty
                                      ? 'Could not load conversations'
                                      : 'Could not refresh. Your conversations are still here.',
                                ),
                                TextButton.icon(
                                  onPressed: () => notifier.loadInquiries(
                                    more: state.hasMore,
                                  ),
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('Retry'),
                                ),
                              ],
                            ),
                          ),
                        if (state.items.isEmpty && !state.failed)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 48),
                            child: Column(
                              children: [
                                Icon(Icons.chat_bubble_outline, size: 44),
                                SizedBox(height: 20),
                                Text('No conversations yet'),
                                SizedBox(height: 12),
                                Text(
                                  'Messages about your listings and inquiries will appear here.',
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                      ],
                    );
                  }
                  if (index <= state.items.length) {
                    final item = state.items[index - 1];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _InquiryCard(
                        item: item,
                        onOpen: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => ChatScreen(
                                inquiryId: item.inquiry.publicId,
                                title: item.counterpart,
                              ),
                            ),
                          );
                          if (context.mounted) notifier.loadInquiries();
                        },
                      ),
                    );
                  }
                  if (state.loadingMore) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (state.hasMore) {
                    return Center(
                      child: OutlinedButton.icon(
                        onPressed: () => notifier.loadInquiries(more: true),
                        icon: const Icon(Icons.expand_more),
                        label: Text(
                          state.failed
                              ? 'Retry next page'
                              : 'Load more conversations',
                        ),
                      ),
                    );
                  }
                  return const SizedBox.shrink();
                },
              ),
            ),
    );
  }
}

class _InquiryCard extends StatelessWidget {
  const _InquiryCard({required this.item, required this.onOpen});
  final InquiryPreview item;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final status = const {
      'open': 'Open',
      'responded': 'Responded',
      'closed': 'Closed',
    }[item.inquiry.status];
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.counterpart,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: item.unread ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                item.inquiry.property?.title ??
                    'Booking or professional inquiry',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: colors.primary),
              ),
              const SizedBox(height: 12),
              Text(item.preview, maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (item.unread)
                    Text(
                      'Unread',
                      style: TextStyle(
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  if (status != null)
                    Text(
                      status,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  if (item.dateLabel != null)
                    Text(
                      item.dateLabel!,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
