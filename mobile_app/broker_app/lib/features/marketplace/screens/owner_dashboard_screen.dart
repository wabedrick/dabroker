import 'package:broker_app/core/auth/owner_access.dart';
import 'package:broker_app/features/marketplace/providers/owner_dashboard_provider.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/bookings/screens/host_booking_list_screen.dart';
import 'package:broker_app/features/inquiries/screens/owner_inquiry_list_screen.dart';
import 'package:broker_app/features/lodgings/screens/host_lodging_list_screen.dart';
import 'package:broker_app/features/properties/screens/owner_property_list_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'marketplace_verification_screen.dart';
import 'subscriptions_screen.dart';

class OwnerDashboardScreen extends ConsumerWidget {
  const OwnerDashboardScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allowed = ref.watch(
      authStateProvider.select((s) => canManageOwnerAccount(s.user)),
    );
    if (!allowed) {
      return Scaffold(
        appBar: AppBar(title: const Text('Owner dashboard')),
        body: const Center(
          child: Text('Sign in with an owner account to manage listings.'),
        ),
      );
    }
    final verification = ref.watch(ownerVerificationSummaryProvider);
    final plan = ref.watch(ownerPlanSummaryProvider);
    Future<void> open(Widget screen) => Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => screen));
    return Scaffold(
      appBar: AppBar(title: const Text('Owner dashboard')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(ownerVerificationSummaryProvider);
          ref.invalidate(ownerPlanSummaryProvider);
          await Future.wait([
            ref
                .read(ownerVerificationSummaryProvider.future)
                .then<void>((_) {}, onError: (Object _, StackTrace _) {}),
            ref
                .read(ownerPlanSummaryProvider.future)
                .then<void>((_) {}, onError: (Object _, StackTrace _) {}),
          ]);
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            Text(
              'Your business, at a glance',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            const Text(
              'Manage your listings, respond to guests and keep your account ready for publication.',
            ),
            const SizedBox(height: 24),
            _AccountCard(
              title: 'Owner verification',
              icon: Icons.verified_user_outlined,
              result: verification,
              onRetry: () => ref.invalidate(ownerVerificationSummaryProvider),
              action: 'Review verification',
              onOpen: () async {
                await open(const MarketplaceVerificationScreen());
                if (context.mounted) {
                  ref.invalidate(ownerVerificationSummaryProvider);
                }
              },
            ),
            const SizedBox(height: 12),
            _AccountCard(
              title: 'Plan and subscription',
              subtitle: 'Personal account · Uganda',
              icon: Icons.workspace_premium_outlined,
              result: plan,
              onRetry: () => ref.invalidate(ownerPlanSummaryProvider),
              action: 'Manage subscription',
              onOpen: () async {
                await open(const SubscriptionsScreen());
                if (context.mounted) ref.invalidate(ownerPlanSummaryProvider);
              },
            ),
            const SizedBox(height: 24),
            Text(
              'Manage your business',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            _Shortcut(
              title: 'My Properties',
              subtitle:
                  'Edit listings, manage rooms and promote eligible properties',
              icon: Icons.home_work_outlined,
              onTap: () => open(const OwnerPropertyListScreen()),
            ),
            _Shortcut(
              title: 'My Lodgings',
              subtitle: 'Manage stays, room inventory and availability',
              icon: Icons.hotel_outlined,
              onTap: () => open(const HostLodgingListScreen()),
            ),
            _Shortcut(
              title: 'Inquiries and messages',
              subtitle: 'Follow up with prospective buyers and tenants',
              icon: Icons.chat_bubble_outline,
              onTap: () => open(const OwnerInquiryListScreen()),
            ),
            _Shortcut(
              title: 'Reservations',
              subtitle: 'Review your guest bookings',
              icon: Icons.event_note_outlined,
              onTap: () => open(const HostBookingListScreen()),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.title,
    required this.icon,
    required this.result,
    required this.onRetry,
    required this.action,
    required this.onOpen,
    this.subtitle,
  });
  final String title, action;
  final String? subtitle;
  final IconData icon;
  final AsyncValue<String> result;
  final VoidCallback onRetry, onOpen;
  @override
  Widget build(BuildContext context) => Card(
    elevation: 0,
    margin: EdgeInsets.zero,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon),
          const SizedBox(height: 12),
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          if (subtitle != null)
            Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          result.when(
            data: (value) => Text(value),
            loading: () => const LinearProgressIndicator(),
            error: (_, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Status could not be loaded.'),
                TextButton(onPressed: onRetry, child: const Text('Retry')),
              ],
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: onOpen, child: Text(action)),
        ],
      ),
    ),
  );
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });
  final String title, subtitle;
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(
    elevation: 0,
    child: ListTile(
      contentPadding: const EdgeInsets.all(16),
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    ),
  );
}
