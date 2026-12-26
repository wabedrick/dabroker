import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/widgets/marketplace_status_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../models/account_activity.dart';
import '../providers/activity_providers.dart';
import 'activity_navigation.dart';
import '../widgets/booking_activity_card.dart';

class ActivityListView extends ConsumerWidget {
  const ActivityListView({super.key, this.onRefresh});
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(activityProvider);
    final controller = ref.read(activityProvider.notifier);
    if (state.loading && state.items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.error != null && state.items.isEmpty) {
      return MarketplaceStatusView(
        tone: FeedbackTone.error,
        icon: Icons.cloud_off_outlined,
        title: 'Could not load your activity',
        message: state.error!,
        onRetry: controller.load,
      );
    }
    if (state.items.isEmpty) {
      // The status view scrolls itself, so pull-to-refresh still works.
      return RefreshIndicator(
        onRefresh: onRefresh ?? controller.load,
        child: const MarketplaceStatusView(
          icon: Icons.notifications_none_outlined,
          title: 'No activity yet',
          message:
              'Bookings, enquiries, auctions, listing reviews and account updates will appear here.',
        ),
      );
    }
    final footer = state.hasMore || state.moreError != null;
    return RefreshIndicator(
      onRefresh: onRefresh ?? controller.load,
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.extentAfter < 400 &&
              state.moreError == null) {
            controller.loadMore();
          }
          return false;
        },
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount:
              state.cards.length +
              (footer ? 1 : 0) +
              (state.error != null ? 1 : 0),
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            if (state.error != null) {
              if (index == 0) {
                return AppNotice.error(
                  message: state.error!,
                  actionLabel: 'Retry',
                  onAction: controller.load,
                );
              }
              index--;
            }
            if (index == state.cards.length) {
              return state.moreError != null
                  ? AppNotice.error(
                      message: state.moreError!,
                      actionLabel: 'Retry',
                      onAction: controller.loadMore,
                    )
                  : state.loadingMore
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : TextButton(
                      onPressed: controller.loadMore,
                      child: const Text('Load more'),
                    );
            }
            final card = state.cards[index];
            final activity = card.latest;
            if (activity.bookingId != null) {
              return BookingActivityCard(
                activity: activity,
                unread: card.unreadIds.isNotEmpty,
                onTap: () {
                  controller.markEntriesRead(card.unreadIds);
                  openActivityTarget(context, ref, activity);
                },
              );
            }
            return _ActivityTile(activity: activity);
          },
        ),
      ),
    );
  }
}

class _ActivityTile extends ConsumerWidget {
  const _ActivityTile({required this.activity});
  final AccountActivity activity;

  static IconData _icon(String family) => switch (family) {
    'booking' => Icons.calendar_today_outlined,
    'inquiry' => Icons.chat_bubble_outline,
    'auction' => Icons.gavel_outlined,
    'listing' => Icons.home_work_outlined,
    'verification' => Icons.verified_user_outlined,
    'payment' => Icons.receipt_long_outlined,
    'subscription' => Icons.workspace_premium_outlined,
    'organization' => Icons.groups_outlined,
    'moderation' => Icons.shield_outlined,
    _ => Icons.notifications_none_outlined,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final target = activity.target;
    final opensSomething = target != null && canOpenActivityTarget(target);
    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      color: activity.isRead
          ? colors.surfaceContainerLow
          : colors.primaryContainer.withValues(alpha: 0.45),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: InkWell(
        onTap: () {
          ref.read(activityProvider.notifier).markRead(activity.id);
          if (opensSomething) openActivityTarget(context, ref, activity);
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(_icon(activity.family), color: colors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      activity.title,
                      style: text.titleMedium?.copyWith(
                        fontWeight: activity.isRead
                            ? FontWeight.w500
                            : FontWeight.w700,
                      ),
                    ),
                    if (activity.body.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(activity.body, style: text.bodyMedium),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      DateFormat('MMM d, h:mm a').format(activity.createdAt),
                      style: text.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (!activity.isRead)
                Semantics(
                  label: 'Unread',
                  child: Container(
                    width: 10,
                    height: 10,
                    margin: const EdgeInsets.only(left: 8, top: 6),
                    decoration: BoxDecoration(
                      color: colors.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
