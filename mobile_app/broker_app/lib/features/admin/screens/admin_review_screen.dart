import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/auth/administration_access.dart';
import 'package:broker_app/core/utils/api_error_handler.dart';
import '../widgets/owner_verification_overview.dart';
import '../widgets/in_person_owner_review.dart';
import '../providers/admin_dashboard_provider.dart';
import '../widgets/admin_access_denied.dart';
import 'dart:typed_data';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/widgets/marketplace_status_view.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../widgets/request_deletion_dialog.dart';

typedef AdminReviewQuery = ({
  bool deletions,
  String status,
  String kind,
  int page,
  String? propertyId,
  String? lodgingId,
});
final adminReviewProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, AdminReviewQuery>((ref, query) async {
      final actor = ref.watch(
        authStateProvider.select(
          (s) => (s.user?.id, canAccessAdministration(s.user)),
        ),
      );
      if (!actor.$2) {
        throw StateError('Administrator access required.');
      }
      final response = await ref
          .watch(dioClientProvider)
          .dio
          .get(
            query.deletions
                ? '/admin/deletion-requests'
                : '/admin/marketplace/verifications',
            queryParameters: {
              'page': query.page,
              if (query.propertyId != null) 'property': query.propertyId,
              if (query.lodgingId != null) 'lodging': query.lodgingId,
              if (query.propertyId == null &&
                  query.lodgingId == null &&
                  query.status != 'all')
                'status': query.status,
              if (!query.deletions &&
                  query.lodgingId == null &&
                  query.kind != 'all')
                'kind': query.kind,
            },
            options: Options(
              extra: const CacheOptions(
                store: null,
                policy: CachePolicy.noCache,
              ).toExtra(),
            ),
          );
      return Map<String, dynamic>.from(response.data as Map);
    });

class AdminReviewScreen extends ConsumerStatefulWidget {
  const AdminReviewScreen({
    super.key,
    this.deletions = false,
    this.propertyId,
    this.lodgingId,
  }) : assert(!deletions || (propertyId == null && lodgingId == null)),
       assert(propertyId == null || lodgingId == null);
  final bool deletions;
  final String? propertyId;
  final String? lodgingId;
  @override
  ConsumerState<AdminReviewScreen> createState() => _AdminReviewScreenState();
}

class _AdminReviewScreenState extends ConsumerState<AdminReviewScreen> {
  String _status = 'pending', _kind = 'identity';
  int _page = 1;
  @override
  Widget build(BuildContext context) {
    if (!canAccessAdministration(ref.watch(authStateProvider).user)) {
      return const AdminAccessDenied();
    }
    final query = (
      deletions: widget.deletions,
      status: _status,
      kind: _kind,
      page: _page,
      propertyId: widget.propertyId,
      lodgingId: widget.lodgingId,
    );
    final result = ref.watch(adminReviewProvider(query));
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.deletions
              ? 'Deletion requests'
              : widget.lodgingId != null
              ? 'Lodging verification'
              : 'Owner verification',
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh requests',
            onPressed: () => ref.invalidate(adminReviewProvider(query)),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          if (widget.propertyId == null && widget.lodgingId == null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Wrap(
                spacing: 16,
                runSpacing: 8,
                children: [
                  DropdownButton<String>(
                    isExpanded: true,
                    itemHeight: null,
                    value: _status,
                    items: [
                      for (final status
                          in widget.deletions
                              ? ['pending', 'approved', 'rejected', 'all']
                              : [
                                  'pending',
                                  'under_review',
                                  'approved',
                                  'rejected',
                                  'suspended',
                                  'all',
                                ])
                        DropdownMenuItem(
                          value: status,
                          child: Text(status.replaceAll('_', ' ')),
                        ),
                    ],
                    onChanged: (value) => setState(() {
                      _status = value!;
                      _page = 1;
                    }),
                  ),
                  if (!widget.deletions)
                    DropdownButton<String>(
                      isExpanded: true,
                      itemHeight: null,
                      value: _kind,
                      items: [
                        for (final kind in [
                          'identity',
                          'ownership',
                          'organization',
                          'authorization',
                          'all',
                        ])
                          DropdownMenuItem(
                            value: kind,
                            child: Text(
                              kind == 'identity' ? 'Owner identity' : kind,
                            ),
                          ),
                      ],
                      onChanged: (value) => setState(() {
                        _kind = value!;
                        _page = 1;
                      }),
                    ),
                ],
              ),
            ),
          Expanded(
            child: result.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, __) => MarketplaceStatusView(
                tone: FeedbackTone.error,
                icon: Icons.cloud_off_outlined,
                title: 'Could not load requests',
                message: ApiErrorHandler.getErrorMessage(error),
                onRetry: () => ref.invalidate(adminReviewProvider(query)),
              ),
              data: (page) {
                final items = (page['data'] as List)
                    .cast<Map<String, dynamic>>();
                final ownerReview = page['owner_review'];
                final lodgingReview = page['lodging_review'];
                if (widget.lodgingId != null && lodgingReview is! Map) {
                  return MarketplaceStatusView(
                    tone: FeedbackTone.error,
                    icon: Icons.hotel_outlined,
                    title: 'Lodging review unavailable',
                    message:
                        'Could not load this lodging’s review details. Refresh and try again.',
                    onRetry: () => ref.invalidate(adminReviewProvider(query)),
                  );
                }
                if (widget.propertyId != null && ownerReview is! Map) {
                  return MarketplaceStatusView(
                    tone: FeedbackTone.error,
                    icon: Icons.person_search_outlined,
                    title: 'Owner information unavailable',
                    message:
                        'Please refresh to load the owner’s verification details.',
                    onRetry: () => ref.invalidate(adminReviewProvider(query)),
                  );
                }
                return RefreshIndicator(
                  onRefresh: () async {
                    await ref
                        .refresh(adminReviewProvider(query).future)
                        .then((_) {});
                  },
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      if (lodgingReview is Map)
                        _LodgingReviewOverview(
                          review: Map<String, dynamic>.from(lodgingReview),
                        )
                      else if (ownerReview is Map)
                        OwnerVerificationOverview(
                          review: Map<String, dynamic>.from(ownerReview),
                          identityStatus: items.isEmpty
                              ? null
                              : items.first['status'] as String?,
                        )
                      else
                        Text(
                          widget.deletions
                              ? 'Records are removed only after a super admin approves the request.'
                              : 'Review identity evidence once to verify an owner. Eligible pending properties are approved automatically.',
                        ),
                      const SizedBox(height: 16),
                      if (widget.lodgingId != null &&
                          lodgingReview is Map &&
                          lodgingReview['can_verify_in_person'] == true &&
                          ref
                                  .watch(authStateProvider)
                                  .user
                                  ?.roles
                                  .contains('super_admin') ==
                              true)
                        InPersonOwnerReview.lodging(
                          lodgingId: widget.lodgingId!,
                          ownerName: lodgingReview['host']['name'].toString(),
                          onVerified: () {
                            ref.invalidate(adminReviewProvider);
                            ref.invalidate(adminDashboardStatsProvider);
                          },
                        ),
                      if (widget.propertyId != null &&
                          ownerReview is Map &&
                          ownerReview['can_verify_in_person'] == true &&
                          ref
                                  .watch(authStateProvider)
                                  .user
                                  ?.roles
                                  .contains('super_admin') ==
                              true)
                        InPersonOwnerReview(
                          propertyId: widget.propertyId!,
                          ownerName: ownerReview['owner']['name'].toString(),
                          onVerified: () {
                            ref.invalidate(adminReviewProvider);
                            ref.invalidate(adminDashboardStatsProvider);
                          },
                        ),
                      if (items.isEmpty && widget.propertyId == null)
                        Text(
                          widget.lodgingId == null
                              ? 'No matching requests.'
                              : 'No host identity or lodging ownership request has been submitted. A super admin can record an in-person review above; otherwise ask the host to submit the missing evidence.',
                        ),
                      for (final item in items)
                        _ReviewCard(
                          key: ValueKey(
                            '${item['public_id'] ?? item['id']}:${item['status']}',
                          ),
                          item: item,
                          deletions: widget.deletions,
                          focusedOwner: widget.propertyId != null,
                          allowDecisions:
                              widget.propertyId == null ||
                              (ownerReview is Map &&
                                  ownerReview['can_review'] == true),
                        ),
                      if (widget.propertyId == null)
                        Wrap(
                          spacing: 12,
                          children: [
                            TextButton(
                              onPressed: _page > 1
                                  ? () => setState(() => _page--)
                                  : null,
                              child: const Text('Previous'),
                            ),
                            Text('Page $_page'),
                            TextButton(
                              onPressed:
                                  _page < (page['last_page'] as int? ?? 1)
                                  ? () => setState(() => _page++)
                                  : null,
                              child: const Text('Next'),
                            ),
                          ],
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _LodgingReviewOverview extends StatelessWidget {
  const _LodgingReviewOverview({required this.review});
  final Map<String, dynamic> review;
  @override
  Widget build(BuildContext context) {
    final host = Map<String, dynamic>.from(review['host'] as Map);
    final lodging = Map<String, dynamic>.from(review['lodging'] as Map);
    final requirements = (review['requirements'] as List? ?? const []).map(
      (e) => e.toString(),
    );
    return Card(
      elevation: 0,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              lodging['title'].toString(),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            Text('Host: ${host['name']}'),
            if (host['email'] != null) SelectableText(host['email'].toString()),
            Text(
              host['email_verified_at'] == null
                  ? 'Email verification required'
                  : 'Email verified',
            ),
            if (review.containsKey('identity_verified'))
              Text(
                review['identity_verified'] == true
                    ? 'Host identity: verified'
                    : 'Host identity: review required',
              ),
            if (review.containsKey('ownership_verified'))
              Text(
                review['ownership_verified'] == true
                    ? 'Lodging ownership and location: verified'
                    : 'Lodging ownership and location: review required',
              ),
            const SizedBox(height: 16),
            Text(
              review['publication_ready'] == true
                  ? 'Ready for listing approval'
                  : 'Before approving this lodging',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final requirement in requirements)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('• $requirement'),
              ),
            const SizedBox(height: 12),
            const Text(
              'Host identity and lodging ownership/location are separate checks. An owner identity statement alone does not verify this lodging. Review submitted evidence below, or use the super admin in-person review when available. For organization requirements, use the main verification queue.',
            ),
            if (review['publication_ready'] == true) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.arrow_back),
                label: const Text('Return to approve lodging'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReviewCard extends ConsumerStatefulWidget {
  const _ReviewCard({
    super.key,
    required this.item,
    required this.deletions,
    this.focusedOwner = false,
    this.allowDecisions = true,
  });
  final Map<String, dynamic> item;
  final bool deletions;
  final bool focusedOwner, allowDecisions;
  @override
  ConsumerState<_ReviewCard> createState() => _ReviewCardState();
}

class _ReviewCardState extends ConsumerState<_ReviewCard> {
  final _reason = TextEditingController();
  bool _busy = false, _reviewed = false, _location = false;
  String? _error;
  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _decide(String status) async {
    if (_busy) return;
    if (widget.deletions && status == 'approved') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Approve deletion?'),
          content: Text(
            'Remove ${widget.item['target_label']} from active use?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Approve deletion'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final item = widget.item;
      final path = widget.deletions
          ? '/admin/deletion-requests/${item['public_id']}'
          : '/admin/marketplace/verifications/${item['id']}';
      await ref
          .read(dioClientProvider)
          .dio
          .patch(
            path,
            data: {
              'status': status,
              if (_reason.text.trim().isNotEmpty) 'reason': _reason.text.trim(),
              if (!widget.deletions) 'location_confirmed': _location,
            },
          );
      if (!mounted) return;
      ref.invalidate(adminReviewProvider);
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.success(content: const Text('Decision saved.')),
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = adminError(error);
          _busy = false;
        });
      }
    }
  }

  Future<void> _evidence(String document) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await ref
          .read(dioClientProvider)
          .dio
          .get<List<int>>(
            '/admin/marketplace/verifications/${widget.item['id']}/documents/$document',
            options: Options(responseType: ResponseType.bytes),
          );
      if (!mounted) return;
      // Evidence deliberately downloads as octet-stream; identify supported image signatures.
      final bytes = response.data ?? <int>[];
      final image =
          bytes.length > 4 &&
          ((bytes[0] == 0xff && bytes[1] == 0xd8) ||
              (bytes[0] == 0x89 &&
                  bytes[1] == 0x50 &&
                  bytes[2] == 0x4e &&
                  bytes[3] == 0x47));
      await showDialog<void>(
        context: context,
        builder: (context) => Dialog(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  image ? 'Private identity evidence' : 'PDF evidence',
                ),
              ),
              if (image)
                Flexible(
                  child: InteractiveViewer(
                    child: Image.memory(Uint8List.fromList(response.data!)),
                  ),
                )
              else
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'Review this PDF from the website: Admin → Owner verification → Download evidence. Then return to save your decision.',
                  ),
                ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ],
          ),
        ),
      );
    } catch (error) {
      if (mounted) setState(() => _error = adminError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final status = item['status'] as String;
    final superAdmin =
        ref.watch(authStateProvider).user?.roles.contains('super_admin') ==
        true;
    final self = item['submitted_by'] == ref.watch(authStateProvider).user?.id;
    final decisions = !widget.allowDecisions
        ? <String>[]
        : widget.deletions
        ? (superAdmin && status == 'pending'
              ? ['approved', 'rejected']
              : <String>[])
        : self
        ? <String>[]
        : switch (status) {
            'pending' => ['under_review', 'approved', 'rejected'],
            'under_review' => ['approved', 'rejected'],
            'approved' => ['suspended'],
            _ => <String>[],
          };
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.deletions
                  ? item['target_label'].toString()
                  : widget.focusedOwner
                  ? 'Identity evidence'
                  : (item['applicant']?['name'] ??
                            'Account ${item['submitted_by']}')
                        .toString(),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text(
              '${item['kind'] ?? item['target_type']} · ${status.replaceAll('_', ' ')}',
            ),
            if (item['verification_method'] == 'in_person')
              const Text('Verified through an in-person super admin review'),
            if (widget.deletions)
              Text(
                'Requested by ${item['requester']?['name'] ?? item['requested_by']}',
              ),
            if (!widget.focusedOwner && item['applicant']?['email'] != null)
              Text(item['applicant']['email'].toString()),
            if (item['listing'] != null)
              Text(item['listing']['title'].toString()),
            if (item['notes'] != null || item['reason'] != null)
              Text((item['reason'] ?? item['notes']).toString()),
            if (item['decision_reason'] != null)
              Text('Decision: ${item['decision_reason']}'),
            if (!widget.deletions && !self)
              Wrap(
                spacing: 8,
                children: [
                  for (final entry in (item['documents'] as List).indexed)
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _evidence(entry.$2.toString()),
                      icon: const Icon(Icons.description_outlined),
                      label: Text('Evidence ${entry.$1 + 1}'),
                    ),
                ],
              ),
            if (self)
              const Text(
                'A separate administrator must review your verification.',
              ),
            if (decisions.isNotEmpty) ...[
              const SizedBox(height: 12),
              if (!widget.deletions && decisions.contains('approved'))
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _reviewed,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _reviewed = value!),
                  title: const Text(
                    'I reviewed all identity/supporting evidence',
                  ),
                ),
              if (!widget.deletions &&
                  item['kind'] == 'ownership' &&
                  decisions.contains('approved'))
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _location,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _location = value!),
                  title: const Text('Listing location confirmed'),
                ),
              TextField(
                controller: _reason,
                enabled: !_busy,
                maxLength: 1000,
                maxLines: 3,
                minLines: 1,
                decoration: const InputDecoration(
                  labelText: 'Decision reason (required to reject/suspend)',
                ),
                onChanged: (_) => setState(() {}),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final next in decisions)
                    FilledButton.tonal(
                      onPressed:
                          _busy ||
                              (['rejected', 'suspended'].contains(next) &&
                                  _reason.text.trim().length < 5) ||
                              (!widget.deletions &&
                                  next == 'approved' &&
                                  (!_reviewed ||
                                      (item['kind'] == 'ownership' &&
                                          !_location)))
                          ? null
                          : () => _decide(next),
                      child: Text(switch (next) {
                        'approved' =>
                          widget.deletions
                              ? 'Approve deletion'
                              : widget.focusedOwner
                              ? 'Approve owner'
                              : 'Approve owner/review',
                        'rejected' => 'Reject',
                        'under_review' => 'Start review',
                        _ => 'Suspend',
                      }),
                    ),
                ],
              ),
            ],
            if (_error != null) AppNotice.error(message: _error!),
          ],
        ),
      ),
    );
  }
}
