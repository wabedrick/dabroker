import 'package:broker_app/app/routes.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The bottom-tab shell. The router owns the tabs (each keeps its own state
/// and back stack); this draws the navigation bar.
class MainScreen extends ConsumerWidget {
  const MainScreen({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const _profileTab = 3;

  void _onTabSelected(BuildContext context, WidgetRef ref, int index) {
    // Guests are asked to sign in on top of the tabs, and continue to their
    // profile afterwards.
    if (index == _profileTab && ref.read(authStateProvider).user == null) {
      context.push(AppRoutes.loginFrom(AppRoutes.profile));
      return;
    }
    navigationShell.goBranch(
      index,
      // Tapping the current tab returns it to its first page.
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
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
            label: 'Properties',
          ),
          NavigationDestination(
            icon: Icon(Icons.hotel_outlined),
            selectedIcon: Icon(Icons.hotel),
            label: 'Lodgings',
          ),
          NavigationDestination(
            icon: Icon(Icons.gavel_outlined),
            selectedIcon: Icon(Icons.gavel),
            label: 'Auctions',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
