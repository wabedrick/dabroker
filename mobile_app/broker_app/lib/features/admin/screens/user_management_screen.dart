import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/auth/administration_access.dart';
import '../widgets/admin_access_denied.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/admin/providers/user_management_provider.dart';
import 'package:flutter/material.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import '../widgets/request_deletion_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';

class UserManagementScreen extends ConsumerStatefulWidget {
  const UserManagementScreen({super.key});

  @override
  ConsumerState<UserManagementScreen> createState() =>
      _UserManagementScreenState();
}

class _UserManagementScreenState extends ConsumerState<UserManagementScreen> {
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          canAccessAdministration(ref.read(authStateProvider).user)) {
        ref.read(userManagementProvider.notifier).loadUsers();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!canAccessAdministration(ref.watch(authStateProvider).user))
      return const AdminAccessDenied();
    final actor = ref.watch(authStateProvider).user;
    final isSuper = actor?.roles.contains('super_admin') == true;
    final state = ref.watch(userManagementProvider);
    final notifier = ref.read(userManagementProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('User Management')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  decoration: const InputDecoration(
                    labelText: 'Search users',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (value) {
                    notifier.setFilter(
                      state.filter.copyWith(search: value, page: 1),
                    );
                  },
                ),
                const SizedBox(height: 16),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Filter by role'),
                ),
                DropdownButton<String>(
                  isExpanded: true,
                  itemHeight: null,
                  value: state.filter.role ?? 'all',
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('All Roles')),
                    DropdownMenuItem(value: 'admin', child: Text('Admin')),
                    DropdownMenuItem(value: 'buyer', child: Text('Buyer')),
                    DropdownMenuItem(value: 'seller', child: Text('Seller')),
                    DropdownMenuItem(value: 'host', child: Text('Host')),
                    DropdownMenuItem(
                      value: 'professional',
                      child: Text('Professional'),
                    ),
                  ],
                  onChanged: (value) {
                    notifier.setFilter(
                      UserManagementFilter(
                        role: value == 'all' ? null : value,
                        search: state.filter.search,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          if (state.isLoading && state.data == null)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else if (state.error != null)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: AppNotice.error(
                  title: 'Could not load users',
                  message: ApiErrorHandler.getErrorMessage(state.error),
                  actionLabel: 'Retry',
                  onAction: () => notifier.loadUsers(),
                ),
              ),
            )
          else if (state.data?.data.isEmpty ?? true)
            Expanded(
              child: Center(
                child:
                    Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.people_outline,
                              size: 64,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant
                                  .withValues(alpha: 0.35),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'No users found',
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
                        .slideY(begin: 0.1, end: 0, curve: Curves.easeOutQuad),
              ),
            )
          else
            Expanded(
              child: ListView.builder(
                itemCount: state.data!.data.length,
                itemBuilder: (context, index) {
                  final user = state.data!.data[index];
                  return ListTile(
                        title: Text(user.name),
                        subtitle: Text(
                          '${user.email ?? user.phone ?? ""}\nRoles: ${user.roles.join(", ")}',
                        ),
                        isThreeLine: true,
                        trailing: PopupMenuButton<String>(
                          tooltip: 'Manage account',
                          onSelected: (action) async {
                            if (action == 'roles')
                              _showEditRoleDialog(
                                context,
                                user,
                                notifier,
                                isSuper,
                              );
                            if (action == 'delete')
                              await requestAdminDeletion(
                                context,
                                'user',
                                user.id.toString(),
                                user.name,
                              );
                            if (action == 'promote') {
                              final confirmed = await showDialog<bool>(
                                context: context,
                                builder: (context) => AlertDialog(
                                  title: const Text('Promote to admin?'),
                                  content: Text(
                                    'Grant administrator access to ${user.name}?',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(context, false),
                                      child: const Text('Cancel'),
                                    ),
                                    FilledButton(
                                      onPressed: () =>
                                          Navigator.pop(context, true),
                                      child: const Text('Promote'),
                                    ),
                                  ],
                                ),
                              );
                              if (confirmed != true) return;
                              try {
                                await notifier.promoteAdmin(user.id);
                              } catch (error) {
                                if (context.mounted)
                                  ScaffoldMessenger.of(context).showAppSnackBar(
                                    AppSnackBar.error(
                                      content: Text(adminError(error)),
                                    ),
                                  );
                              }
                            }
                          },
                          itemBuilder: (_) => [
                            if (isSuper ||
                                !user.roles.any(
                                  const {'admin', 'super_admin'}.contains,
                                ))
                              const PopupMenuItem(
                                value: 'roles',
                                child: Text('Edit marketplace roles'),
                              ),
                            if (isSuper &&
                                !user.roles.any(
                                  const {'admin', 'super_admin'}.contains,
                                ))
                              PopupMenuItem(
                                value: 'promote',
                                enabled:
                                    user.status == 'active' &&
                                    user.emailVerifiedAt != null,
                                child: const Text('Promote to admin'),
                              ),
                            if (actor?.id != user.id &&
                                !user.roles.contains('super_admin') &&
                                (isSuper || !user.roles.contains('admin')))
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text('Request deletion'),
                              ),
                          ],
                        ),
                      )
                      .animate(delay: (index * 50).ms)
                      .fade(duration: 400.ms)
                      .slideY(begin: 0.1, end: 0, curve: Curves.easeOutQuad);
                },
              ),
            ),
          if (state.data != null)
            SafeArea(
              top: false,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton(
                    onPressed: !state.isLoading && state.filter.page > 1
                        ? () => notifier.setFilter(
                            state.filter.copyWith(page: state.filter.page - 1),
                          )
                        : null,
                    child: const Text('Previous'),
                  ),
                  Text('Page ${state.filter.page}'),
                  TextButton(
                    onPressed: !state.isLoading && state.data!.meta.hasMore
                        ? () => notifier.setFilter(
                            state.filter.copyWith(page: state.filter.page + 1),
                          )
                        : null,
                    child: const Text('Next'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  void _showEditRoleDialog(
    BuildContext context,
    User user,
    UserManagementNotifier notifier,
    bool isSuper,
  ) {
    showDialog(
      context: context,
      builder: (context) => _EditRoleDialog(
        user: user,
        notifier: notifier,
        canManageAdmins: isSuper,
      ),
    );
  }
}

class _EditRoleDialog extends StatefulWidget {
  final User user;
  final UserManagementNotifier notifier;
  final bool canManageAdmins;

  const _EditRoleDialog({
    required this.user,
    required this.notifier,
    required this.canManageAdmins,
  });

  @override
  State<_EditRoleDialog> createState() => _EditRoleDialogState();
}

class _EditRoleDialogState extends State<_EditRoleDialog> {
  late List<String> _selectedRoles;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _selectedRoles = List.from(widget.user.roles);
  }

  @override
  Widget build(BuildContext context) {
    final allRoles = {
      'buyer',
      'seller',
      'host',
      'professional',
      if (widget.canManageAdmins) 'admin',
      ...widget.user.roles.where(
        (role) => ['broker', 'traditional_broker', 'agent'].contains(role),
      ),
    };

    return AlertDialog(
      title: Text('Edit Roles for ${widget.user.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: allRoles.map((role) {
            return CheckboxListTile(
              title: Text(role.toUpperCase()),
              value: _selectedRoles.contains(role),
              onChanged: (checked) {
                setState(() {
                  if (checked == true) {
                    _selectedRoles.add(role);
                  } else {
                    _selectedRoles.remove(role);
                  }
                });
              },
            );
          }).toList(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isLoading
              ? null
              : () async {
                  setState(() => _isLoading = true);
                  try {
                    await widget.notifier.updateUserRole(
                      widget.user.id.toString(),
                      _selectedRoles,
                    );
                    if (!context.mounted) return;
                    Navigator.pop(context);
                  } catch (e) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showAppSnackBar(
                      AppSnackBar.error(
                        content: Text(ApiErrorHandler.getErrorMessage(e)),
                      ),
                    );
                    setState(() => _isLoading = false);
                  }
                },
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ],
    );
  }
}
