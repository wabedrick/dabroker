import 'package:broker_app/core/widgets/marketplace_status_view.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/inquiries/providers/owner_inquiry_provider.dart';
import 'package:broker_app/features/inquiries/screens/chat_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

class OwnerInquiryListScreen extends ConsumerStatefulWidget {
  const OwnerInquiryListScreen({super.key});
  @override
  ConsumerState<OwnerInquiryListScreen> createState() => _InquiryListState();
}

class _InquiryListState extends ConsumerState<OwnerInquiryListScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(ownerInquiryListProvider.notifier).loadInquiries(),
    );
  }

  Future<void> _refresh() =>
      ref.read(ownerInquiryListProvider.notifier).loadInquiries();
  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(authStateProvider).user?.id;
    return Scaffold(
      appBar: AppBar(title: const Text('Inquiries & messages')),
      body: ref
          .watch(ownerInquiryListProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => MarketplaceStatusView(
              icon: Icons.cloud_off_outlined,
              title: 'Could not load conversations',
              message: 'Check your connection and try again.',
              onRetry: _refresh,
            ),
            data: (items) => RefreshIndicator(
              onRefresh: _refresh,
              child: items.isEmpty
                  ? const MarketplaceStatusView(
                      icon: Icons.chat_bubble_outline,
                      title: 'No conversations yet',
                      message:
                          'Messages about your listings and inquiries will appear here.',
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final inquiry = items[index];
                        final other = inquiry.sender?.id == userId
                            ? inquiry.owner?.name
                            : inquiry.sender?.name;
                        final messages = [...inquiry.messages]
                          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
                        final last = messages.isEmpty ? null : messages.last;
                        return Card(
                          elevation: 0,
                          margin: EdgeInsets.zero,
                          clipBehavior: Clip.antiAlias,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                            side: BorderSide(
                              color: Theme.of(
                                context,
                              ).colorScheme.outlineVariant,
                            ),
                          ),
                          child: InkWell(
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => ChatScreen(
                                  inquiryId: inquiry.publicId,
                                  title: other ?? 'Conversation',
                                ),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    inquiry.property?.title ??
                                        'Professional inquiry',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    other ?? 'Conversation',
                                    style: Theme.of(context).textTheme.bodyLarge
                                        ?.copyWith(
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.primary,
                                        ),
                                  ),
                                  if (last != null) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      last.message,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      DateFormat(
                                        'MMM d, y · HH:mm',
                                      ).format(last.createdAt.toLocal()),
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
    );
  }
}
