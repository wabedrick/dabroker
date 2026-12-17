import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/auth/administration_access.dart';
import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:dio/dio.dart';
import '../providers/admin_dashboard_provider.dart';
import 'admin_review_screen.dart';
import '../widgets/admin_access_denied.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import '../widgets/request_deletion_dialog.dart';
// ignore: unused_import
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/admin/providers/admin_property_provider.dart';
import 'package:broker_app/features/properties/screens/property_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:broker_app/core/utils/image_helper.dart';

class AdminPropertyListScreen extends ConsumerStatefulWidget {
  const AdminPropertyListScreen({super.key});

  @override
  ConsumerState<AdminPropertyListScreen> createState() =>
      _AdminPropertyListScreenState();
}

class _AdminPropertyListScreenState
    extends ConsumerState<AdminPropertyListScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!canAccessAdministration(ref.watch(authStateProvider).user)) {
      return const AdminAccessDenied();
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Manage Properties'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Pending'),
            Tab(text: 'Approved'),
            Tab(text: 'Rejected'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          _PropertyList(status: 'pending'),
          _PropertyList(status: 'approved'),
          _PropertyList(status: 'rejected'),
        ],
      ),
    );
  }
}

class _PropertyList extends ConsumerWidget {
  const _PropertyList({required this.status});

  final String status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(adminPropertiesProvider(status));

    return state.when(
      data: (properties) {
        if (properties.isEmpty) {
          return RefreshIndicator(
            onRefresh: () =>
                ref.read(adminPropertiesProvider(status).notifier).load(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                SizedBox(
                  height: MediaQuery.of(context).size.height * 0.7,
                  child: Center(
                    child:
                        Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.domain_disabled,
                                  size: 64,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant
                                      .withValues(alpha: 0.35),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'No properties found',
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant,
                                      ),
                                ),
                              ],
                            )
                            .animate()
                            .fade(duration: 400.ms)
                            .slideY(
                              begin: 0.1,
                              end: 0,
                              curve: Curves.easeOutQuad,
                            ),
                  ),
                ),
              ],
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: () =>
              ref.read(adminPropertiesProvider(status).notifier).load(),
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: properties.length,
            itemBuilder: (context, index) {
              final property = properties[index];
              return _AdminPropertyTile(property: property, status: status)
                  .animate(delay: (index * 50).ms)
                  .fade(duration: 400.ms)
                  .slideY(begin: 0.1, end: 0, curve: Curves.easeOutQuad);
            },
          ),
        );
      },
      error: (e, s) => Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                ApiErrorHandler.getErrorMessage(e),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () =>
                    ref.read(adminPropertiesProvider(status).notifier).load(),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
      loading: () => const Center(child: CircularProgressIndicator()),
    );
  }
}

class _AdminPropertyTile extends ConsumerWidget {
  const _AdminPropertyTile({required this.property, required this.status});

  final Property property;
  final String status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final imageUrl = property.gallery?.isNotEmpty == true
        ? (property.gallery!.first.thumbnailUrl ?? property.gallery!.first.url)
        : null;

    final location = [
      property.city,
      property.country,
    ].where((e) => e != null && e.isNotEmpty).join(', ');

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        children: [
          ListTile(
            leading: imageUrl != null && imageUrl.isNotEmpty
                ? Image.network(
                    ImageHelper.fixUrl(imageUrl),
                    width: 50,
                    height: 50,
                    fit: BoxFit.cover,
                    // Decode near display size instead of the full photo.
                    // Twice the box width still fills a square crop for
                    // photos up to 2:1 in either orientation.
                    cacheWidth: (100 * MediaQuery.devicePixelRatioOf(context))
                        .ceil(),
                    errorBuilder: (context, error, stackTrace) {
                      return Container(
                        width: 50,
                        height: 50,
                        color: Colors.grey[300],
                        child: const Icon(Icons.broken_image),
                      );
                    },
                  )
                : Container(
                    width: 50,
                    height: 50,
                    color: Colors.grey[300],
                    child: const Icon(Icons.home),
                  ),
            title: Text(
              property.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              location.isNotEmpty ? location : 'No location',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: status == 'pending'
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Approve property',
                        icon: const Icon(Icons.check, color: Colors.green),
                        onPressed: () => _approve(context, ref),
                      ),
                      IconButton(
                        tooltip: 'Reject property',
                        icon: const Icon(Icons.close, color: Colors.red),
                        onPressed: () => _reject(context, ref),
                      ),
                    ],
                  )
                : null,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PropertyDetailScreen(propertyId: property.id),
                ),
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8, bottom: 8),
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => requestAdminDeletion(
                  context,
                  'property',
                  property.id,
                  property.title,
                ),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Request deletion'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _approve(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Approve Property'),
        content: const Text('Are you sure you want to approve this property?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Approve'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await ref
            .read(adminPropertiesProvider(status).notifier)
            .approve(property.id);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showAppSnackBar(
            AppSnackBar.success(content: const Text("Property approved.")),
          );
        }
      } catch (e) {
        if (context.mounted) {
          await _showApprovalError(context, ref, e);
        }
      }
    }
  }

  Future<void> _showApprovalError(
    BuildContext context,
    WidgetRef ref,
    Object error,
  ) async {
    final data = error is DioException ? error.response?.data : null;
    final errors = data is Map ? data['errors'] : null;
    final needsVerification =
        error is DioException &&
        error.response?.statusCode == 422 &&
        errors is Map &&
        errors.containsKey('verification');
    final review = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Property could not be approved'),
        content: SingleChildScrollView(
          child: Text(ApiErrorHandler.getErrorMessage(error)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Close'),
          ),
          if (needsVerification)
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Review owner verification'),
            ),
        ],
      ),
    );
    if (review != true || !context.mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AdminReviewScreen(propertyId: property.id),
      ),
    );
    if (!context.mounted) return;
    // Owner approval can automatically publish pending properties.
    ref.invalidate(adminPropertiesProvider);
    ref.invalidate(adminDashboardStatsProvider);
  }

  Future<void> _reject(BuildContext context, WidgetRef ref) async {
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reject Property'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Please provide a reason for rejection:'),
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(hintText: 'Reason'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reject'),
          ),
        ],
      ),
    );

    if (confirmed == true && reasonController.text.isNotEmpty) {
      try {
        await ref
            .read(adminPropertiesProvider(status).notifier)
            .reject(property.id, reasonController.text);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showAppSnackBar(
            AppSnackBar.success(content: const Text("Property rejected.")),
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
  }
}
