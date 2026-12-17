import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/widgets/skeleton_box.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../providers/notification_counters_provider.dart';

/// The app bar bell with an unread badge, for signed-in accounts. Counters
/// refresh before and after the notifications page opens.
class NotificationAction extends ConsumerWidget {
  const NotificationAction({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signedIn = ref.watch(
      authStateProvider.select((state) => state.user != null),
    );
    if (!signedIn) return const SizedBox.shrink();

    final state = ref.watch(notificationCountersProvider);
    final tooltip = _NotificationBadge.buildTooltip(state);

    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          IconButton(
            tooltip: tooltip,
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () async {
              final notifier = ref.read(notificationCountersProvider.notifier);
              await notifier.refresh();
              if (context.mounted) {
                await context.push(AppRoutes.notifications);
                await notifier.refresh();
              }
            },
          ),
          Positioned(
            right: 8,
            top: 6,
            child: IgnorePointer(child: _NotificationBadge(state: state)),
          ),
        ],
      ),
    );
  }
}

class _NotificationBadge extends StatelessWidget {
  const _NotificationBadge({required this.state});

  final NotificationCountersState state;

  static String? buildTooltip(NotificationCountersState state) {
    final counters = state.counters;
    if (counters == null) return 'Notifications';

    final totalUnread = counters.badgeTotal;

    if (totalUnread <= 0) return 'Notifications';

    return 'Unread notifications: $totalUnread\n'
        'Unread activity: ${counters.unreadNotifications ?? counters.unreadInquiries + counters.buyerUnreadInquiries}\n'
        'Favorite updates: ${counters.unreadFavorites}\n'
        'Pending reservations: ${counters.pendingReservations}\n'
        'Confirmed bookings: ${counters.confirmedBookings}';
  }

  @override
  Widget build(BuildContext context) {
    if (state.isLoading && state.counters == null) {
      return const SkeletonBox(width: 18, height: 18, borderRadius: 9);
    }

    final counters = state.counters;
    if (counters == null) return const SizedBox.shrink();

    final totalUnread = counters.badgeTotal;

    if (totalUnread <= 0) {
      return const SizedBox.shrink();
    }

    final label = totalUnread > 9 ? '9+' : '$totalUnread';

    return Semantics(
      label: 'Unread notifications: $label',
      child: Container(
        constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.error,
          borderRadius: BorderRadius.circular(999),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.onError,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
