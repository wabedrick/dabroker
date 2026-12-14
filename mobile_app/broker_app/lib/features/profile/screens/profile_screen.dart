import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/auth/owner_access.dart';
import 'package:broker_app/core/auth/administration_access.dart';
import 'package:broker_app/features/marketplace/screens/owner_dashboard_screen.dart';
import 'package:broker_app/features/auctions/screens/auction_list_screen.dart';
import 'package:broker_app/features/admin/screens/admin_dashboard_screen.dart';
import 'package:broker_app/features/saved_listings/screens/saved_listings_screen.dart';
import 'package:broker_app/core/theme/theme_mode_tile.dart';
import 'package:broker_app/features/marketplace/screens/marketplace_catalog_screen.dart';
import 'package:broker_app/features/marketplace/screens/organizations_screen.dart';
import 'package:broker_app/features/marketplace/screens/marketplace_verification_screen.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/auth/screens/welcome_screen.dart';
import 'package:broker_app/features/bookings/screens/booking_list_screen.dart';
import 'package:broker_app/features/bookings/screens/host_booking_list_screen.dart';
import 'package:broker_app/features/inquiries/screens/owner_inquiry_list_screen.dart';
import 'package:broker_app/features/lodgings/screens/host_lodging_list_screen.dart';
import 'package:broker_app/features/profile/screens/edit_profile_screen.dart';
import 'package:broker_app/features/properties/screens/owner_property_list_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateProvider);
    final user = authState.user;

    if (user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                'Account settings',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const ThemeModeTile(),
            Expanded(
              child: Center(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const WelcomeScreen()),
                    );
                  },
                  child: const Text('Sign In'),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final isAdmin = canAccessAdministration(user);
    final isHost = canManageOwnerAccount(user);
    final isOwner = isHost;

    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Edit Profile',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => EditProfileScreen(user: user),
                ),
              );
            },
          ),
        ],
      ),
      body: ListView(
        children: [
          // Custom Themed Profile Header
          Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.5),
              ),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 36,
                  backgroundColor: colorScheme.primary,
                  foregroundColor: colorScheme.onPrimary,
                  child: Text(
                    user.name.isNotEmpty ? user.name[0].toUpperCase() : 'U',
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.name,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        user.email ?? user.phone ?? '',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (user.roles.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          children: user.roles
                              .map(
                                (role) => Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colorScheme.primary.withValues(
                                      alpha: 0.15,
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    role.replaceAll('_', ' '),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: colorScheme.primary,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),

          if (isAdmin)
            Card(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: ListTile(
                leading: const Icon(Icons.admin_panel_settings_outlined),
                title: const Text('Admin Dashboard'),
                subtitle: const Text('Review owners, users and listings'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AdminDashboardScreen(),
                  ),
                ),
              ),
            ),
          if (!user.roles.contains('admin') &&
              !user.roles.contains('super_admin'))
            for (final capability in ['seller', 'host', 'professional'])
              if (!user.roles.contains(capability))
                ListTile(
                  leading: Icon(switch (capability) {
                    'seller' => Icons.home_work_outlined,
                    'host' => Icons.hotel_outlined,
                    _ => Icons.work_outline,
                  }),
                  title: Text(switch (capability) {
                    'seller' => 'List my own property',
                    'host' => 'List my accommodation',
                    _ => 'Add professional service provider role',
                  }),
                  enabled: !authState.isLoading,
                  onTap: () async {
                    final enabled = await ref
                        .read(authStateProvider.notifier)
                        .enableOwnerCapability(capability);
                    if (!context.mounted) return;
                    final message = enabled
                        ? 'Account role added.'
                        : ref.read(authStateProvider).error;
                    ScaffoldMessenger.of(context).showAppSnackBar(
                      AppSnackBar.error(
                        content: Text(message ?? 'Please try again.'),
                      ),
                    );
                  },
                ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
            child: Text(
              'Your marketplace',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.favorite_border),
            title: const Text('Saved listings'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const SavedListingsScreen(),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.gavel_outlined),
            title: const Text('Auctions'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const AuctionListScreen(),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.business_outlined),
            title: const Text('Property-owning organizations'),
            subtitle: Text('My account ID: ${user.id}'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const OrganizationsScreen()),
            ),
          ),
          if (isHost) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
              child: Text(
                'Manage your business',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.space_dashboard_outlined),
              title: const Text('Owner dashboard'),
              subtitle: const Text('Listings, verification and subscriptions'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const OwnerDashboardScreen()),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.list_alt_outlined),
              title: const Text('Owner plans and promotions'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const MarketplaceCatalogScreen(),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.verified_user_outlined),
              title: const Text('My owner verification'),
              subtitle: const Text(
                'Submit documents and check your review status',
              ),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const MarketplaceVerificationScreen(),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.hotel_outlined),
              title: const Text('My Lodgings'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const HostLodgingListScreen(),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.book_online_outlined),
              title: const Text('Reservations (Host)'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const HostBookingListScreen(),
                  ),
                );
              },
            ),
          ],
          if (isOwner) ...[
            ListTile(
              leading: const Icon(Icons.home_work_outlined),
              title: const Text('My Properties'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const OwnerPropertyListScreen(),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.question_answer_outlined),
              title: const Text('Inquiries & Messages'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const OwnerInquiryListScreen(),
                  ),
                );
              },
            ),
          ],
          ListTile(
            leading: const Icon(Icons.history_outlined),
            title: const Text('My Bookings'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const BookingListScreen()),
              );
            },
          ),

          const Divider(indent: 16, endIndent: 16),

          const ThemeModeTile(),

          const Divider(indent: 16, endIndent: 16),

          ListTile(
            leading: Icon(
              Icons.power_settings_new_rounded,
              color: colorScheme.error,
            ),
            title: Text(
              'Logout',
              style: TextStyle(
                color: colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
            onTap: () async {
              await ref.read(authStateProvider.notifier).logout();
              if (context.mounted) {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const WelcomeScreen()),
                  (route) => false,
                );
              }
            },
          ),
        ],
      ),
    );
  }
}
