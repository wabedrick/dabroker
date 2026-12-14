import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/features/marketplace/screens/marketplace_verification_screen.dart';
import 'package:broker_app/features/marketplace/screens/property_boost_screen.dart';
import 'package:broker_app/features/properties/models/property_listing_form.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/properties/providers/owner_property_provider.dart';
import 'package:broker_app/features/properties/screens/add_property_screen.dart';
import 'package:broker_app/features/properties/screens/manage_rooms_screen.dart';
import 'package:broker_app/features/properties/screens/property_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:broker_app/features/marketplace/widgets/owner_listing_widgets.dart';
import 'package:broker_app/core/utils/money_format.dart';

class OwnerPropertyListScreen extends ConsumerStatefulWidget {
  const OwnerPropertyListScreen({super.key});

  @override
  ConsumerState<OwnerPropertyListScreen> createState() =>
      _OwnerPropertyListScreenState();
}

class _OwnerPropertyListScreenState
    extends ConsumerState<OwnerPropertyListScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _lastTab = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging || _lastTab == _tabController.index) {
        return;
      }
      _lastTab = _tabController.index;
      final provider = ownerPropertiesProvider(
        const [null, 'pending', 'approved', 'rejected'][_lastTab],
      );
      if (ref.exists(provider)) {
        ref.read(provider.notifier).refresh();
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Properties'),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: const [
            Tab(text: 'All'),
            Tab(text: 'Pending'),
            Tab(text: 'Approved'),
            Tab(text: 'Rejected'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          _OwnerPropertyList(status: null),
          _OwnerPropertyList(status: 'pending'),
          _OwnerPropertyList(status: 'approved'),
          _OwnerPropertyList(status: 'rejected'),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add property',
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AddPropertyScreen()),
          );
          if (mounted) ref.invalidate(ownerPropertiesProvider);
        },
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _OwnerPropertyList extends ConsumerWidget {
  const _OwnerPropertyList({this.status});

  final String? status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(ownerPropertiesProvider(status));

    final notifier = ref.read(ownerPropertiesProvider(status).notifier);
    return OwnerListingList<Property>(
      state: state,
      refresh: notifier.refresh,
      loadMore: notifier.loadMore,
      emptyText: 'No properties in this view yet.',
      itemBuilder: (_, property) =>
          _OwnerPropertyTile(property: property, status: status),
    );
  }
}

class _OwnerPropertyTile extends ConsumerWidget {
  const _OwnerPropertyTile({required this.property, this.status});

  final Property property;
  final String? status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(
      ownerPropertiesProvider(
        status,
      ).select((s) => s.busyIds.contains(property.id)),
    );
    final imageUrl = property.gallery?.isNotEmpty == true
        ? (property.gallery!.first.thumbnailUrl ?? property.gallery!.first.url)
        : null;

    final location = [
      property.city,
      property.country,
    ].where((e) => e != null && e.isNotEmpty).join(', ');

    Future<void> open() async {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PropertyDetailScreen(
            propertyId: property.id,
            initialProperty: property,
          ),
        ),
      );
      if (context.mounted) {
        ref.read(ownerPropertiesProvider(status).notifier).refresh();
      }
    }

    return OwnerListingCard(
      title: property.title,
      location: location,
      imageUrl: imageUrl,
      status: property.status ?? 'draft',
      available: property.isAvailable,
      category: property.category,
      price: property.price == null
          ? 'Price not set'
          : '${formatMoney(property.price, property.currency, fractionDigits: 0, compact: false)}${property.category == 'rent' ? ' / month' : ''}',
      onOpen: open,
      buttons: [
        TextButton.icon(
          onPressed: busy ? null : () => _handleAction(context, ref, 'edit'),
          icon: const Icon(Icons.edit_outlined, size: 18),
          label: const Text('Edit'),
        ),
      ],
      actions: PopupMenuButton<String>(
        tooltip: 'Property actions',
        enabled: !busy,
        onSelected: (value) => _handleAction(context, ref, value),
        itemBuilder: (context) {
          final items = <PopupMenuEntry<String>>[
            PopupMenuItem(
              value: 'availability',
              child: Text(
                property.isAvailable == true
                    ? 'Mark unavailable'
                    : 'Mark available',
              ),
            ),
            if (property.status == 'approved' && property.isAvailable == true)
              const PopupMenuItem(
                value: 'promote',
                child: Row(
                  children: [
                    Icon(Icons.campaign_outlined, size: 20),
                    SizedBox(width: 8),
                    Text('Promote property'),
                  ],
                ),
              ),
            if (property.identityChecks?.identityVerified != true)
              const PopupMenuItem(
                value: 'verify_owner',
                child: Text('Verify owner account'),
              ),
            const PopupMenuItem(
              value: 'verify_ownership',
              child: Text('Optional property documents'),
            ),
            const PopupMenuItem(
              value: 'edit',
              child: Row(
                children: [
                  Icon(Icons.edit, size: 20),
                  SizedBox(width: 8),
                  Text('Edit'),
                ],
              ),
            ),
          ];

          if (PropertyListingForm.assetType(
                    property.type ?? '',
                    property.metadata ?? {},
                  ) !=
                  'land' &&
              (property.category == 'rent' || property.type == 'apartment')) {
            items.add(
              const PopupMenuItem(
                value: 'rooms',
                child: Row(
                  children: [
                    Icon(Icons.meeting_room, size: 20),
                    SizedBox(width: 8),
                    Text('Manage Rooms'),
                  ],
                ),
              ),
            );
          }

          items.add(const PopupMenuDivider());
          items.add(
            PopupMenuItem(
              value: 'delete',
              child: Row(
                children: [
                  Icon(
                    Icons.delete,
                    color: Theme.of(context).colorScheme.error,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Delete',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ),
            ),
          );
          return items;
        },
      ),
    );
  }

  Future<void> _handleAction(
    BuildContext context,
    WidgetRef ref,
    String action,
  ) async {
    if (action == 'availability') {
      try {
        await ref
            .read(ownerPropertiesProvider(status).notifier)
            .changeAvailability(property.id, property.isAvailable != true);
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showAppSnackBar(
            AppSnackBar.error(
              content: const Text(
                'Could not change availability. Please retry.',
              ),
            ),
          );
        }
      }
      return;
    }
    if (action == 'promote') {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PropertyBoostScreen(propertyId: property.id),
        ),
      );
      return;
    }
    if (action == 'verify_owner') {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => const MarketplaceVerificationScreen(),
        ),
      );
      if (context.mounted) {
        ref.read(ownerPropertiesProvider(status).notifier).refresh();
      }
      return;
    }
    if (action == 'verify_ownership') {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => MarketplaceVerificationScreen(
            kind: 'property',
            subject: property.id,
          ),
        ),
      );
      return;
    }
    switch (action) {
      case 'edit':
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => AddPropertyScreen(property: property),
          ),
        );
        if (context.mounted) {
          ref.read(ownerPropertiesProvider(status).notifier).refresh();
        }
        break;
      case 'rooms':
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ManageRoomsScreen(property: property),
          ),
        );
        break;
      case 'delete':
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete Property'),
            content: const Text(
              'Are you sure you want to delete this property? This action cannot be undone.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                child: const Text('Delete'),
              ),
            ],
          ),
        );

        if (confirmed == true && context.mounted) {
          try {
            await ref
                .read(ownerPropertiesProvider(status).notifier)
                .delete(property.id);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showAppSnackBar(
                AppSnackBar.success(content: const Text("Property deleted.")),
              );
            }
          } catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showAppSnackBar(
                AppSnackBar.error(
                  content: Text(ApiErrorHandler.getErrorMessage(e)),
                ),
              );
            }
          }
        }
        break;
    }
  }
}
