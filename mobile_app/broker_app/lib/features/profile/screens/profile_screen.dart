import 'package:broker_app/app/routes.dart';
import 'package:broker_app/core/auth/administration_access.dart';
import 'package:broker_app/core/auth/owner_access.dart';
import 'package:broker_app/core/config/legal_links.dart';
import 'package:broker_app/core/providers/app_features_provider.dart';
import 'package:broker_app/core/theme/theme_mode_tile.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/widgets/legal_links.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/profile/widgets/profile_photo_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  /// Roles anyone can add to their own account.
  static const _capabilities = {
    'seller': (icon: Icons.home_work_outlined, label: 'List my own property'),
    'host': (icon: Icons.hotel_outlined, label: 'List my accommodation'),
  };

  Future<void> _addCapability(
    BuildContext context,
    WidgetRef ref,
    String capability,
  ) async {
    final added = await ref
        .read(authStateProvider.notifier)
        .enableOwnerCapability(capability);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showAppSnackBar(
      added
          ? AppSnackBar.success(content: const Text('Account role added.'))
          : AppSnackBar.error(
              content: Text(
                ref.read(authStateProvider).error ?? 'Please try again.',
              ),
            ),
    );
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    await ref.read(authStateProvider.notifier).logout();
    if (context.mounted) replaceStackWith(context, AppRoutes.welcome);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(authStateProvider);
    final user = account.user;
    if (user == null) return const _SignedOut();

    final manages = canManageOwnerAccount(user);
    final plans = manages && ref.watch(digitalPurchasesProvider);
    final isStaff =
        user.roles.contains('admin') || user.roles.contains('super_admin');
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Edit Profile',
            onPressed: () => context.push(AppRoutes.editProfile),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              _ProfileHeader(user: user),
              if (canAccessAdministration(user))
                _ProfileGroup(
                  title: 'Administration',
                  children: [
                    _ProfileLink(
                      icon: Icons.admin_panel_settings_outlined,
                      title: 'Admin Dashboard',
                      subtitle: 'Review owners, users and listings',
                      onTap: () => context.push(AppRoutes.admin),
                    ),
                  ],
                ),
              _ProfileGroup(
                title: 'Activity',
                children: [
                  _ProfileLink(
                    icon: Icons.luggage_outlined,
                    title: 'My bookings',
                    onTap: () => context.go(AppRoutes.bookings),
                  ),
                  _ProfileLink(
                    icon: Icons.favorite_border,
                    title: 'Saved listings',
                    onTap: () => context.go(AppRoutes.saved),
                  ),
                  _ProfileLink(
                    icon: Icons.gavel_outlined,
                    title: 'Auctions',
                    onTap: () => context.go(AppRoutes.auctions),
                  ),
                ],
              ),
              _ProfileGroup(
                title: 'Hosting',
                children: [
                  if (manages) ...[
                    _ProfileLink(
                      icon: Icons.space_dashboard_outlined,
                      title: 'Owner dashboard',
                      subtitle: plans
                          ? 'Listings, verification and subscriptions'
                          : 'Listings and verification',
                      onTap: () => context.push(AppRoutes.ownerDashboard),
                    ),
                    _ProfileLink(
                      icon: Icons.home_work_outlined,
                      title: 'My properties',
                      onTap: () => context.push(AppRoutes.ownerProperties),
                    ),
                    _ProfileLink(
                      icon: Icons.hotel_outlined,
                      title: 'My lodgings',
                      onTap: () => context.push(AppRoutes.hostLodgings),
                    ),
                    _ProfileLink(
                      icon: Icons.book_online_outlined,
                      title: 'Guest reservations',
                      onTap: () => context.push(AppRoutes.reservations()),
                    ),
                    _ProfileLink(
                      icon: Icons.question_answer_outlined,
                      title: 'Inquiries and messages',
                      onTap: () => context.push(AppRoutes.ownerInquiries),
                    ),
                    _ProfileLink(
                      icon: Icons.verified_user_outlined,
                      title: 'My owner verification',
                      subtitle: 'Send documents and check your review',
                      onTap: () => context.push(AppRoutes.verification()),
                    ),
                    if (plans)
                      _ProfileLink(
                        icon: Icons.workspace_premium_outlined,
                        title: 'Owner plans and promotions',
                        onTap: () => context.push(AppRoutes.catalog()),
                      ),
                  ],
                  if (!isStaff)
                    for (final MapEntry(key: capability, :value)
                        in _capabilities.entries)
                      if (!user.roles.contains(capability))
                        _ProfileLink(
                          icon: value.icon,
                          title: value.label,
                          trailing: Icons.add,
                          onTap: account.isLoading
                              ? null
                              : () => _addCapability(context, ref, capability),
                        ),
                  _ProfileLink(
                    icon: Icons.business_outlined,
                    title: 'Property-owning organizations',
                    onTap: () => context.push(AppRoutes.organizations),
                  ),
                ],
              ),
              const _LegalGroup(),
              _ProfileGroup(
                title: 'Settings',
                children: [
                  const ThemeModeTile(),
                  _ProfileLink(
                    icon: Icons.block_outlined,
                    title: 'Blocked people',
                    onTap: () => context.push(AppRoutes.blockedPeople),
                  ),
                  ListTile(
                    leading: Icon(Icons.logout, color: colors.error),
                    title: Text(
                      'Log out',
                      style: TextStyle(color: colors.error),
                    ),
                    onTap: () => _signOut(context, ref),
                  ),
                  ListTile(
                    leading: Icon(
                      Icons.delete_forever_outlined,
                      color: colors.error,
                    ),
                    title: Text(
                      'Delete account',
                      style: TextStyle(color: colors.error),
                    ),
                    onTap: () => context.push(AppRoutes.deleteAccount),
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

class _SignedOut extends StatelessWidget {
  const _SignedOut();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Profile')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        const SizedBox(height: 24),
        Text(
          'Sign in to see your bookings, saved listings and account.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 16),
        Center(
          child: ElevatedButton(
            onPressed: () => context.push(AppRoutes.welcome),
            child: const Text('Sign In'),
          ),
        ),
        const _LegalGroup(),
        const _ProfileGroup(title: 'Settings', children: [ThemeModeTile()]),
      ],
    ),
  );
}

/// Help and the policies, readable signed in or out.
class _LegalGroup extends StatelessWidget {
  const _LegalGroup();

  @override
  Widget build(BuildContext context) => _ProfileGroup(
    title: 'Help and policies',
    children: [
      for (final page in LegalPage.values)
        _ProfileLink(
          icon: switch (page) {
            LegalPage.terms => Icons.description_outlined,
            LegalPage.guidelines => Icons.groups_outlined,
            LegalPage.privacy => Icons.privacy_tip_outlined,
            LegalPage.refunds => Icons.currency_exchange_outlined,
            LegalPage.support => Icons.help_outline,
          },
          title: page.title,
          trailing: Icons.open_in_new,
          onTap: () => openLegalPage(context, page),
        ),
    ],
  );
}

/// Photo, name, contact and the account's roles.
class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({required this.user});

  final User user;

  static String _roleLabel(String role) {
    final words = role.replaceAll('_', ' ');
    return words.isEmpty ? '' : words[0].toUpperCase() + words.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final contact = user.email ?? user.phone ?? '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          ProfilePhotoButton(user: user, radius: 40),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(user.name, style: theme.textTheme.headlineMedium),
                if (contact.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    contact,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
                if (user.roles.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final role in user.roles)
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.secondaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            child: Text(
                              _roleLabel(role),
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: colors.onSecondaryContainer,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A titled card holding related links.
class _ProfileGroup extends StatelessWidget {
  const _ProfileGroup({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: theme.textTheme.headlineSmall),
          ),
          const SizedBox(height: 10),
          Material(
            color: theme.colorScheme.surfaceContainerLowest,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
            child: Column(
              children: [
                for (final (index, child) in children.indexed) ...[
                  if (index > 0) const Divider(height: 1, indent: 56),
                  child,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileLink extends StatelessWidget {
  const _ProfileLink({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.trailing = Icons.chevron_right,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final IconData trailing;

  /// Null while the link cannot be used.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle!),
    trailing: Icon(trailing),
    enabled: onTap != null,
    onTap: onTap,
  );
}
