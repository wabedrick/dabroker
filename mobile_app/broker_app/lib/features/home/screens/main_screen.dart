import 'package:broker_app/app/routes.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/home/providers/home_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The bottom-tab shell. The router owns the tabs (each keeps its own state
/// and back stack); this draws the navigation bar.
class MainScreen extends ConsumerWidget {
  const MainScreen({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const _explore = 1;

  /// Tabs that need an account, and where to continue after signing in.
  static const _accountTabs = {
    2: AppRoutes.saved,
    3: AppRoutes.bookings,
    4: AppRoutes.profile,
  };

  void _onTabSelected(BuildContext context, WidgetRef ref, int index) {
    // Guests are asked to sign in on top of the tabs, and continue to the
    // tab they chose afterwards.
    final accountTab = _accountTabs[index];
    if (accountTab != null && ref.read(authStateProvider).user == null) {
      context.push(AppRoutes.loginFrom(accountTab));
      return;
    }
    // Tabs stay open in the background, so bring what changes elsewhere up
    // to date when one is chosen.
    switch (index) {
      case 0:
        refreshHomeAuctions(ref);
      case 2:
        refreshSavedTab(ref);
      case 3:
        refreshBookingsTab(ref);
    }
    navigationShell.goBranch(
      index,
      // Tapping the current tab returns it to its first page. Explore stays
      // on the list being browsed.
      initialLocation:
          index == navigationShell.currentIndex && index != _explore,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopScope(
      // Back from another tab returns to Home before leaving the app.
      canPop: navigationShell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) navigationShell.goBranch(0);
      },
      child: Scaffold(
        body: navigationShell,
        bottomNavigationBar: NavigationBar(
          height: 80,
          labelBehavior: MediaQuery.textScalerOf(context).scale(14) > 20
              ? NavigationDestinationLabelBehavior.onlyShowSelected
              : NavigationDestinationLabelBehavior.alwaysShow,
          selectedIndex: navigationShell.currentIndex,
          onDestinationSelected: (index) => _onTabSelected(context, ref, index),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.explore_outlined),
              selectedIcon: Icon(Icons.explore),
              label: 'Explore',
            ),
            NavigationDestination(
              icon: Icon(Icons.favorite_outline_rounded),
              selectedIcon: Icon(Icons.favorite_rounded),
              label: 'Saved',
            ),
            NavigationDestination(
              icon: Icon(Icons.calendar_today_outlined),
              selectedIcon: Icon(Icons.calendar_month),
              label: 'Bookings',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}
