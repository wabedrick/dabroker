import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/auth/administration_access.dart';
import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/core/utils/image_helper.dart';
import 'package:broker_app/core/utils/money_format.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/lodgings/screens/lodging_detail_screen.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/admin_lodging_provider.dart';
import '../widgets/admin_access_denied.dart';
import '../widgets/request_deletion_dialog.dart';
import 'admin_review_screen.dart';

class AdminLodgingListScreen extends ConsumerWidget {
  const AdminLodgingListScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!canAccessAdministration(
      ref.watch(authStateProvider.select((s) => s.user)),
    )) {
      return const AdminAccessDenied();
    }
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Manage Lodgings'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Pending'),
              Tab(text: 'Approved'),
              Tab(text: 'Rejected'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _LodgingList(status: 'pending'),
            _LodgingList(status: 'approved'),
            _LodgingList(status: 'rejected'),
          ],
        ),
      ),
    );
  }
}

class _LodgingList extends ConsumerWidget {
  const _LodgingList({required this.status});
  final String status;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(adminLodgingsProvider(status));
    final notifier = ref.read(adminLodgingsProvider(status).notifier);
    final actor = ref.watch(authStateProvider.select((s) => s.user?.id));
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: RefreshIndicator(
          onRefresh: () => notifier.load(),
          child: ListView.builder(
            key: PageStorageKey('admin-stays-$actor-$status'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
            itemCount: state.items.length + 2,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(switch (status) {
                        'pending' => 'Review before publication',
                        'approved' => 'Published stays',
                        _ => 'Listings needing changes',
                      }, style: Theme.of(context).textTheme.headlineSmall),
                      const SizedBox(height: 8),
                      Text(
                        switch (status) {
                          'pending' =>
                            'Check the stay, host and supporting evidence before making a decision.',
                          'approved' =>
                            'Review published accommodation and request removal when needed.',
                          _ =>
                            'Rejected stays remain available here for administrative review.',
                        },
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (state.refreshing)
                        const Padding(
                          padding: EdgeInsets.only(top: 16),
                          child: LinearProgressIndicator(),
                        ),
                    ],
                  ),
                );
              }
              if (index <= state.items.length) {
                final lodging = state.items[index - 1];
                return _LodgingCard(
                  key: ValueKey('$actor:${lodging.id}'),
                  lodging: lodging,
                  status: status,
                );
              }
              return Column(
                children: [
                  if (state.loading)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: CircularProgressIndicator(),
                    ),
                  if (state.error != null) ...[
                    const Icon(Icons.cloud_off_outlined),
                    const SizedBox(height: 8),
                    Text(
                      state.items.isEmpty
                          ? 'Could not load lodgings.'
                          : 'Could not refresh. Your last update is still shown.',
                    ),
                    const SizedBox(height: 8),
                    Text(ApiErrorHandler.getErrorMessage(state.error!)),
                    TextButton(
                      onPressed: () =>
                          notifier.load(more: state.page > 0 && state.hasMore),
                      child: const Text('Retry'),
                    ),
                  ] else if (!state.loading && state.items.isEmpty) ...[
                    const SizedBox(height: 48),
                    Icon(
                      Icons.hotel_outlined,
                      size: 48,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 16),
                    Text('No $status lodgings'),
                    const SizedBox(height: 8),
                    const Text('Pull down to check for updates.'),
                  ] else if (state.hasMore)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: OutlinedButton.icon(
                        onPressed: state.loadingMore || state.refreshing
                            ? null
                            : () => notifier.load(more: true),
                        icon: state.loadingMore
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.expand_more),
                        label: Text(
                          state.loadingMore ? 'Loading…' : 'Load more lodgings',
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _LodgingCard extends ConsumerWidget {
  const _LodgingCard({super.key, required this.lodging, required this.status});
  final Lodging lodging;
  final String status;

  Future<void> _review(BuildContext context, WidgetRef ref) async {
    final actor = ref.read(authStateProvider).user?.id;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AdminReviewScreen(lodgingId: lodging.id),
      ),
    );
    if (context.mounted && ref.read(authStateProvider).user?.id == actor) {
      ref.invalidate(adminLodgingsProvider);
      ref.invalidate(adminLodgingActionProvider(lodging.id));
    }
  }

  Future<void> _decide(
    BuildContext context,
    WidgetRef ref, {
    bool reject = false,
  }) async {
    final actor = ref.read(authStateProvider).user?.id;
    if (!canAccessAdministration(ref.read(authStateProvider).user)) return;
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _DecisionDialog(title: lodging.title, reject: reject),
    );
    if (result == null ||
        !context.mounted ||
        ref.read(authStateProvider).user?.id != actor ||
        !canAccessAdministration(ref.read(authStateProvider).user)) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final accepted = await ref
        .read(adminLodgingActionProvider(lodging.id).notifier)
        .decide(reason: reject ? result : null);
    if (context.mounted &&
        ref.read(authStateProvider).user?.id == actor &&
        accepted) {
      messenger.showAppSnackBar(
        AppSnackBar.success(
          content: Text(reject ? "Lodging rejected." : "Lodging approved."),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final action = ref.watch(adminLodgingActionProvider(lodging.id));
    final busy = action.isLoading;
    final error = action.hasError ? action.error : null;
    final validation = error is DioException ? error.response?.data : null;
    final needsVerification =
        validation is Map &&
        validation['errors'] is Map &&
        (validation['errors'] as Map).containsKey('verification');
    final photo = lodging.media?.firstOrNull;
    final url = photo?.previewUrl ?? photo?.thumbUrl ?? photo?.url;
    final location = [
      lodging.city,
      lodging.country,
    ].whereType<String>().where((e) => e.isNotEmpty).join(', ');
    void details() => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            LodgingDetailScreen(lodgingId: lodging.id, initialLodging: lodging),
      ),
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 24),
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            label: 'View ${lodging.title}',
            child: InkWell(
              onTap: busy ? null : details,
              child: SizedBox(
                height: 170,
                child: url == null || url.isEmpty
                    ? ColoredBox(
                        color: colors.surfaceContainerHighest,
                        child: Icon(
                          Icons.hotel_outlined,
                          size: 48,
                          color: colors.onSurfaceVariant,
                        ),
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) => CachedNetworkImage(
                          imageUrl: ImageHelper.fixUrl(url),
                          fit: BoxFit.cover,
                          memCacheWidth:
                              (constraints.maxWidth *
                                      MediaQuery.devicePixelRatioOf(context))
                                  .ceil()
                                  .clamp(128, 1200),
                          placeholder: (_, __) =>
                              ColoredBox(color: colors.surfaceContainerHighest),
                          errorWidget: (_, __, ___) => ColoredBox(
                            color: colors.surfaceContainerHighest,
                            child: const Icon(Icons.hotel_outlined),
                          ),
                        ),
                      ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Chip(
                      avatar: Icon(switch (status) {
                        'pending' => Icons.schedule,
                        'approved' => Icons.check_circle_outline,
                        _ => Icons.edit_note,
                      }, size: 18),
                      label: Text(switch (status) {
                        'pending' => 'Pending review',
                        'approved' => 'Approved',
                        _ => 'Rejected',
                      }),
                    ),
                    if (lodging.type != null)
                      Chip(label: Text(lodging.type!.replaceAll('_', ' '))),
                  ],
                ),
                const SizedBox(height: 12),
                Text(lodging.title, style: theme.textTheme.titleLarge),
                if (location.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      location,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                Text(
                  '${formatMoney(lodging.pricePerNight, lodging.currency)} / night',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                Text('Host: ${lodging.host?.name ?? 'Not supplied'}'),
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    if (lodging.totalRooms != null)
                      Text('${lodging.totalRooms} rooms'),
                    if (lodging.maxGuests != null)
                      Text('Up to ${lodging.maxGuests} guests'),
                  ],
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.errorContainer,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              needsVerification
                                  ? 'Verification needed before approval'
                                  : 'Decision could not be confirmed',
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: colors.onErrorContainer,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              ApiErrorHandler.getErrorMessage(error),
                              style: TextStyle(color: colors.onErrorContainer),
                            ),
                            if (!needsVerification)
                              const Text(
                                'Refresh the list before retrying if the connection was interrupted.',
                              ),
                            if (needsVerification)
                              TextButton.icon(
                                onPressed: busy
                                    ? null
                                    : () => _review(context, ref),
                                icon: const Icon(Icons.fact_check_outlined),
                                label: const Text('Resolve verification'),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    if (status == 'pending')
                      FilledButton.icon(
                        onPressed: busy ? null : () => _decide(context, ref),
                        icon: busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.check),
                        label: Text(busy ? 'Saving decision…' : 'Approve'),
                      ),
                    OutlinedButton.icon(
                      onPressed: busy ? null : () => _review(context, ref),
                      icon: const Icon(Icons.verified_user_outlined),
                      label: const Text('Verify host & lodging'),
                    ),
                    TextButton(
                      onPressed: busy ? null : details,
                      child: const Text('View lodging'),
                    ),
                    if (status == 'pending')
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => _decide(context, ref, reject: true),
                        style: TextButton.styleFrom(
                          foregroundColor: colors.error,
                        ),
                        child: const Text('Reject'),
                      ),
                    TextButton.icon(
                      onPressed: busy
                          ? null
                          : () => requestAdminDeletion(
                              context,
                              'lodging',
                              lodging.id,
                              lodging.title,
                            ),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Request deletion'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DecisionDialog extends ConsumerStatefulWidget {
  const _DecisionDialog({required this.title, required this.reject});
  final String title;
  final bool reject;
  @override
  ConsumerState<_DecisionDialog> createState() => _DecisionDialogState();
}

class _DecisionDialogState extends ConsumerState<_DecisionDialog> {
  final reason = TextEditingController();
  final form = GlobalKey<FormState>();
  late final int? actor = ref.read(authStateProvider).user?.id;
  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(authStateProvider).user;
    final validActor = account?.id == actor && canAccessAdministration(account);
    return AlertDialog(
      title: Text(widget.reject ? 'Reject lodging?' : 'Approve lodging?'),
      content: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title),
              const SizedBox(height: 16),
              if (!validActor)
                const Text(
                  'Your account changed. Close this review and sign in again.',
                )
              else if (widget.reject)
                TextFormField(
                  controller: reason,
                  maxLines: 3,
                  maxLength: 2000,
                  decoration: const InputDecoration(
                    labelText: 'Reason for rejection',
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Please explain what needs to change.'
                      : null,
                )
              else
                const Text(
                  'Publish this lodging once all required verification checks pass.',
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: !validActor
              ? null
              : () {
                  if (form.currentState!.validate()) {
                    Navigator.pop(
                      context,
                      widget.reject ? reason.text.trim() : 'approve',
                    );
                  }
                },
          child: Text(widget.reject ? 'Confirm rejection' : 'Confirm approval'),
        ),
      ],
    );
  }
}
