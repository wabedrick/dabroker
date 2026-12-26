import 'package:broker_app/features/bookings/widgets/booking_decision_dialog.dart';
import 'package:go_router/go_router.dart';
import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/errors/request_failure.dart';
import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/widgets/marketplace_status_view.dart';
import 'package:broker_app/core/widgets/skeleton_box.dart';
import 'package:broker_app/data/models/booking.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/notifications/models/notification_item.dart';
import 'package:broker_app/features/notifications/providers/notification_counters_provider.dart';
import 'package:broker_app/features/notifications/providers/notification_list_provider.dart';
import 'package:broker_app/features/notifications/providers/activity_providers.dart';
import 'package:broker_app/features/notifications/screens/activity_list_view.dart';
import 'package:broker_app/features/notifications/widgets/booking_activity_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

class NotificationScreen extends ConsumerStatefulWidget {
  const NotificationScreen({super.key});

  @override
  ConsumerState<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends ConsumerState<NotificationScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  /// `null` is the Activity tab; the rest are lists for this account.
  late final List<NotificationCategory?> _tabs;

  @override
  void initState() {
    super.initState();
    final roles = ref.read(authStateProvider).user?.roles ?? const <String>[];
    final propertyOwner = roles.any(const {'owner', 'seller'}.contains);
    final host = roles.contains('host');
    // Everyone can enquire and book; owners and hosts also receive enquiries,
    // saves and reservations for their listings.
    _tabs = [
      null,
      if (propertyOwner || host) NotificationCategory.receivedInquiries,
      if (host) NotificationCategory.reservations,
      NotificationCategory.inquiries,
      NotificationCategory.bookings,
      if (propertyOwner)
        NotificationCategory.interestedBuyers
      else
        NotificationCategory.favorites,
    ];

    _tabController = TabController(length: _tabs.length, vsync: this);
    _tabController.addListener(_handleTabChange);
    Future.microtask(
      () => ref.read(notificationCountersProvider.notifier).refresh(),
    );
  }

  @override
  void dispose() {
    _tabController.removeListener(_handleTabChange);
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onActivity = _tabs[_tabController.index] == null;
    final unreadCount = ref.watch(
      notificationCountersProvider.select(
        (state) => state.counters?.unreadNotifications ?? 0,
      ),
    );
    final hasUnread = ref.watch(
      activityProvider.select(
        (state) =>
            !state.markingAll &&
            (state.hasUnread ||
                (state.page > 0 && state.hasMore && unreadCount > 0)),
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [for (final tab in _tabs) Tab(text: tab?.label ?? 'Activity')],
        ),
        actions: [
          if (onActivity && hasUnread)
            IconButton(
              tooltip: 'Mark all as read',
              icon: const Icon(Icons.done_all),
              onPressed: () async {
                final done = await ref
                    .read(activityProvider.notifier)
                    .markAllRead();
                if (!done && context.mounted) {
                  ScaffoldMessenger.of(context).showAppSnackBar(
                    AppSnackBar.error(
                      content: const Text(
                        'Could not mark notifications as read. Please try again.',
                      ),
                    ),
                  );
                }
              },
            ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _refreshCurrentTab,
          ),
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          for (final tab in _tabs)
            tab == null
                ? ActivityListView(onRefresh: _refreshCurrentTab)
                : _NotificationListView(
                    category: tab,
                    onViewReservations:
                        tab == NotificationCategory.bookings &&
                            _tabs.contains(NotificationCategory.reservations)
                        ? () => _tabController.animateTo(
                            _tabs.indexOf(NotificationCategory.reservations),
                          )
                        : null,
                  ),
        ],
      ),
    );
  }

  Future<void> _refreshCurrentTab() async {
    final tab = _tabs[_tabController.index];
    await Future.wait([
      if (tab == null)
        ref.read(activityProvider.notifier).load()
      else
        ref.read(notificationListProvider.notifier).load(tab, force: true),
      ref.read(notificationCountersProvider.notifier).refresh(),
    ]);
  }

  void _handleTabChange() {
    if (_tabController.indexIsChanging) return;
    setState(() {});
    final tab = _tabs[_tabController.index];
    if (tab != null) ref.read(notificationListProvider.notifier).load(tab);
  }
}

class _NotificationListView extends ConsumerWidget {
  const _NotificationListView({
    required this.category,
    this.onViewReservations,
  });

  final VoidCallback? onViewReservations;

  final NotificationCategory category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final map = ref.watch(notificationListProvider);
    final asyncValue = map[category];

    return RefreshIndicator(
      onRefresh: () async {
        await ref
            .read(notificationListProvider.notifier)
            .load(category, force: true);
        await ref.read(notificationCountersProvider.notifier).refresh();
      },
      child: Builder(
        builder: (context) {
          if (asyncValue == null ||
              asyncValue is AsyncLoading<List<NotificationItem>>) {
            return const _NotificationSkeletonList();
          }

          return asyncValue.when(
            data: (items) {
              if (items.isEmpty) {
                if (category == NotificationCategory.bookings) {
                  return MarketplaceStatusView(
                    icon: Icons.luggage_outlined,
                    title: 'No stays booked as a guest yet',
                    message: onViewReservations == null
                        ? 'When you book a stay, you’ll see its dates and status here.'
                        : 'Bookings you make appear here. Guest requests for your properties are in Reservations.',
                    action: onViewReservations == null
                        ? null
                        : FilledButton.tonalIcon(
                            onPressed: onViewReservations,
                            icon: const Icon(Icons.event_note_rounded),
                            label: const Text('View reservations'),
                          ),
                  );
                }
                if (category == NotificationCategory.reservations) {
                  return const MarketplaceStatusView(
                    icon: Icons.event_note_rounded,
                    title: 'No reservations yet',
                    message:
                        'When guests request a stay at your properties, you’ll see it here.',
                  );
                }
                return _EmptyState(category: category);
              }
              return ListView.separated(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                physics: const AlwaysScrollableScrollPhysics(),
                itemBuilder: (_, index) =>
                    _NotificationTile(item: items[index]),
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemCount: items.length,
              );
            },
            error: (error, _) => _ErrorState(category: category, error: error),
            loading: () => const _NotificationSkeletonList(),
          );
        },
      ),
    );
  }
}

class _NotificationSkeletonList extends StatelessWidget {
  const _NotificationSkeletonList();

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      physics: const AlwaysScrollableScrollPhysics(),
      itemBuilder: (_, __) => const _NotificationSkeletonTile(),
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemCount: 6,
    );
  }
}

class _NotificationSkeletonTile extends StatelessWidget {
  const _NotificationSkeletonTile();

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SkeletonBox(width: 48, height: 48, borderRadius: 24),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              SkeletonBox(width: 160, height: 16),
              SizedBox(height: 8),
              SkeletonBox(width: double.infinity, height: 14),
              SizedBox(height: 6),
              SkeletonBox(width: 120, height: 12),
            ],
          ),
        ),
      ],
    );
  }
}

class _NotificationTile extends ConsumerWidget {
  const _NotificationTile({required this.item});

  final NotificationItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final formatter = DateFormat('MMM d, h:mm a');
    final colorScheme = Theme.of(context).colorScheme;
    final accent = switch (item.category) {
      NotificationCategory.favorites ||
      NotificationCategory.interestedBuyers => colorScheme.error,
      NotificationCategory.bookings ||
      NotificationCategory.reservations => colorScheme.tertiary,
      _ => colorScheme.primary,
    };

    final isPendingReservation =
        item.category == NotificationCategory.reservations &&
        item.metadata?['status'] == 'pending';
    final isBooking =
        item.category == NotificationCategory.reservations ||
        item.category == NotificationCategory.bookings;
    final status = item.metadata?['status']?.toString() ?? '';

    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: accent.withAlpha((0.15 * 255).round())),
      ),
      color: item.isRead
          ? Theme.of(context).cardColor
          : Theme.of(
              context,
            ).colorScheme.primary.withAlpha((0.05 * 255).round()),
      child: InkWell(
        onTap: () {
          if (item.category == NotificationCategory.reservations) {
            final id = item.metadata?['public_id']?.toString() ?? item.id;
            context.push(AppRoutes.booking(id));
          } else if (item.category == NotificationCategory.bookings &&
              item.metadata != null) {
            try {
              final booking = Booking.fromJson(item.metadata!);
              context.push(AppRoutes.booking(booking.publicId), extra: booking);
            } catch (e) {
              ScaffoldMessenger.of(context).showAppSnackBar(
                AppSnackBar.error(
                  content: Text(ApiErrorHandler.getErrorMessage(e)),
                ),
              );
            }
          } else if ((item.category == NotificationCategory.inquiries ||
                  item.category == NotificationCategory.receivedInquiries) &&
              item.metadata != null) {
            try {
              final inquiryId = item.metadata!['inquiry_id'] as String?;
              if (inquiryId != null) {
                context.push(AppRoutes.chat(inquiryId, title: item.title));
              }
            } catch (e) {
              ScaffoldMessenger.of(context).showAppSnackBar(
                AppSnackBar.error(
                  content: Text(ApiErrorHandler.getErrorMessage(e)),
                ),
              );
            }
          } else if ((item.category == NotificationCategory.favorites ||
                  item.category == NotificationCategory.interestedBuyers) &&
              item.relatedPropertyId != null) {
            try {
              // Try to deserialize the property from metadata to avoid re-fetching
              Property? initialProperty;
              if (item.metadata != null) {
                try {
                  initialProperty = Property.fromJson(item.metadata!);
                } catch (e) {
                  // If deserialization fails, we'll fetch it by ID
                  debugPrint(
                    'Could not deserialize property from metadata: $e',
                  );
                }
              }

              context.push(
                AppRoutes.property(item.relatedPropertyId!),
                extra: initialProperty,
              );
            } catch (e) {
              ScaffoldMessenger.of(context).showAppSnackBar(
                AppSnackBar.error(
                  content: Text(ApiErrorHandler.getErrorMessage(e)),
                ),
              );
            }
          }
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: accent.withAlpha((0.15 * 255).round()),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(switch (item.category) {
                      NotificationCategory.favorites ||
                      NotificationCategory.interestedBuyers =>
                        Icons.favorite_outline,
                      NotificationCategory.bookings => Icons.calendar_today,
                      NotificationCategory.reservations =>
                        Icons.bedroom_parent_outlined,
                      _ => Icons.chat_bubble_outline,
                    }, color: accent),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 6),
                        if (isBooking)
                          Wrap(
                            spacing: 10,
                            runSpacing: 4,
                            children: [
                              if (status.isNotEmpty)
                                Text(
                                  '${status[0].toUpperCase()}${status.substring(1)}',
                                  style: Theme.of(context).textTheme.labelMedium
                                      ?.copyWith(
                                        color: status == 'cancelled'
                                            ? colorScheme.error
                                            : colorScheme.primary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                              Text(
                                'Ref #${shortBookingReference(item.metadata?['public_id']?.toString() ?? item.id)}',
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                              ),
                            ],
                          )
                        else
                          Text(
                            formatter.format(item.createdAt),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colorScheme.onSurfaceVariant),
                          ),
                        const SizedBox(height: 6),
                        Text(
                          item.body,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (isPendingReservation) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          try {
                            final bookingId =
                                item.metadata?['public_id']?.toString() ??
                                item.id;
                            final reason = await askBookingReason(
                              context,
                              'Decline reservation?',
                            );
                            if (!context.mounted || reason == null) return;
                            await ref
                                .read(notificationListProvider.notifier)
                                .rejectBooking(bookingId, reason);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showAppSnackBar(
                                AppSnackBar.success(
                                  content: const Text("Booking rejected."),
                                ),
                              );
                            }
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showAppSnackBar(
                                AppSnackBar.error(
                                  content: Text(
                                    ApiErrorHandler.getErrorMessage(e),
                                  ),
                                ),
                              );
                            }
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Theme.of(context).colorScheme.error,
                          side: BorderSide(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                        child: const Text('Reject'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () async {
                          try {
                            final bookingId =
                                item.metadata?['public_id']?.toString() ??
                                item.id;
                            await ref
                                .read(notificationListProvider.notifier)
                                .approveBooking(bookingId);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showAppSnackBar(
                                AppSnackBar.success(
                                  content: const Text("Booking approved."),
                                ),
                              );
                            }
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showAppSnackBar(
                                AppSnackBar.error(
                                  content: Text(
                                    ApiErrorHandler.getErrorMessage(e),
                                  ),
                                ),
                              );
                            }
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Theme.of(
                            context,
                          ).colorScheme.primary,
                          foregroundColor: Theme.of(
                            context,
                          ).colorScheme.onPrimary,
                        ),
                        child: const Text('Approve'),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.category});
  final NotificationCategory category;
  @override
  Widget build(BuildContext context) => MarketplaceStatusView(
    icon: switch (category) {
      NotificationCategory.inquiries ||
      NotificationCategory.receivedInquiries => Icons.chat_outlined,
      NotificationCategory.favorites ||
      NotificationCategory.interestedBuyers => Icons.favorite_border,
      _ => Icons.calendar_month_outlined,
    },
    title: 'No ${category.label.toLowerCase()} updates yet',
    message: 'Updates about your conversations and listings will appear here.',
  );
}

class _ErrorState extends ConsumerWidget {
  const _ErrorState({required this.category, required this.error});
  final NotificationCategory category;
  final Object error;

  String get message {
    final failure = RequestFailure.from(error);
    return switch (failure.statusCode ?? 0) {
      401 => 'Your session has expired. Please sign in again.',
      403 => 'This account does not have access to these updates.',
      404 =>
        'This list is unavailable on the server. Please check for updates.',
      >= 500 =>
        'The server could not load this list (HTTP ${failure.statusCode}). Please try again shortly.',
      _ => failure.message,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => MarketplaceStatusView(
    tone: FeedbackTone.error,
    icon: Icons.cloud_off_outlined,
    title: 'Could not load ${category.label.toLowerCase()}',
    message: message,
    onRetry: () =>
        ref.read(notificationListProvider.notifier).load(category, force: true),
  );
}
