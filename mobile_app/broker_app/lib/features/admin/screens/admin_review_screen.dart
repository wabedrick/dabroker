import 'package:broker_app/core/auth/administration_access.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/widgets/marketplace_status_view.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/admin_review.dart';
import '../providers/admin_review_controller.dart';
import '../providers/admin_review_providers.dart';
import '../widgets/admin_access_denied.dart';
import '../widgets/in_person_owner_review.dart';
import '../widgets/owner_verification_overview.dart';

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
  final _route = Object();

  AdminReviewKey get _key => (
    route: _route,
    scope: (
      deletions: widget.deletions,
      propertyId: widget.propertyId,
      lodgingId: widget.lodgingId,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authStateProvider).user;
    if (!canAccessAdministration(user)) {
      return const AdminAccessDenied();
    }
    final superAdmin = user?.roles.contains('super_admin') == true;
    final provider = adminReviewProvider(_key);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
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
            onPressed: controller.load,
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
                    value: state.status,
                    items: [
                      for (final status in controller.statusFilters)
                        DropdownMenuItem(
                          value: status,
                          child: Text(status.replaceAll('_', ' ')),
                        ),
                    ],
                    onChanged: (value) => controller.load(status: value),
                  ),
                  if (!widget.deletions)
                    DropdownButton<String>(
                      isExpanded: true,
                      itemHeight: null,
                      value: state.kind,
                      items: [
                        for (final kind in verificationKindFilters)
                          DropdownMenuItem(
                            value: kind,
                            child: Text(
                              kind == 'identity' ? 'Owner identity' : kind,
                            ),
                          ),
                      ],
                      onChanged: (value) => controller.load(kind: value),
                    ),
                ],
              ),
            ),
          Expanded(
            child: state.result.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => MarketplaceStatusView(
                tone: FeedbackTone.error,
                icon: Icons.cloud_off_outlined,
                title: 'Could not load requests',
                message: error is AdminReviewFailure
                    ? error.message
                    : 'Could not complete the request.',
                onRetry: controller.load,
              ),
              data: (page) {
                final ownerReview = page.ownerReview;
                final lodgingReview = page.lodgingReview;
                if (widget.lodgingId != null && lodgingReview == null) {
                  return MarketplaceStatusView(
                    tone: FeedbackTone.error,
                    icon: Icons.hotel_outlined,
                    title: 'Lodging review unavailable',
                    message:
                        'Could not load this lodging’s review details. Refresh and try again.',
                    onRetry: controller.load,
                  );
                }
                if (widget.propertyId != null && ownerReview == null) {
                  return MarketplaceStatusView(
                    tone: FeedbackTone.error,
                    icon: Icons.person_search_outlined,
                    title: 'Owner information unavailable',
                    message:
                        'Please refresh to load the owner’s verification details.',
                    onRetry: controller.load,
                  );
                }
                final items = page.items;
                return RefreshIndicator(
                  onRefresh: controller.load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      if (lodgingReview != null)
                        _LodgingReviewOverview(review: lodgingReview)
                      else if (ownerReview != null)
                        OwnerVerificationOverview(
                          review: ownerReview,
                          identityStatus: items.isEmpty
                              ? null
                              : items.first.status,
                        )
                      else
                        Text(
                          widget.deletions
                              ? 'Records are removed only after a super admin approves the request.'
                              : 'Review identity evidence once to verify an owner. Eligible pending properties are approved automatically.',
                        ),
                      const SizedBox(height: 16),
                      // The server also refuses in-person overrides from
                      // anyone but a super admin.
                      if (widget.lodgingId != null &&
                          lodgingReview != null &&
                          lodgingReview.canVerifyInPerson &&
                          superAdmin)
                        InPersonOwnerReview.lodging(
                          lodgingId: widget.lodgingId!,
                          ownerName: lodgingReview.hostName,
                          onVerified: controller.recordedElsewhere,
                        ),
                      if (widget.propertyId != null &&
                          ownerReview != null &&
                          ownerReview.canVerifyInPerson &&
                          superAdmin)
                        InPersonOwnerReview(
                          propertyId: widget.propertyId!,
                          ownerName: ownerReview.ownerName,
                          onVerified: controller.recordedElsewhere,
                        ),
                      if (items.isEmpty && widget.propertyId == null)
                        Text(
                          widget.lodgingId == null
                              ? 'No matching requests.'
                              : 'No host identity or lodging ownership request has been submitted. A super admin can record an in-person review above; otherwise ask the host to submit the missing evidence.',
                        ),
                      for (final item in items)
                        _ReviewCard(
                          key: ValueKey('${item.id}:${item.status}'),
                          reviewKey: _key,
                          item: item,
                          deletions: widget.deletions,
                          focusedOwner: widget.propertyId != null,
                          decisions: availableDecisions(
                            item,
                            deletions: widget.deletions,
                            superAdmin: superAdmin,
                            reviewerId: user?.id,
                            allowDecisions:
                                widget.propertyId == null ||
                                (ownerReview?.canReview ?? false),
                          ),
                          ownSubmission:
                              !widget.deletions &&
                              isOwnSubmission(item, user?.id),
                        ),
                      if (widget.propertyId == null)
                        Wrap(
                          spacing: 12,
                          children: [
                            TextButton(
                              onPressed: state.page > 1
                                  ? () => controller.load(page: state.page - 1)
                                  : null,
                              child: const Text('Previous'),
                            ),
                            Text('Page ${state.page}'),
                            TextButton(
                              onPressed: state.page < page.lastPage
                                  ? () => controller.load(page: state.page + 1)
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
  final LodgingReview review;
  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              review.lodgingTitle,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            Text('Host: ${review.hostName}'),
            if (review.hostEmail != null) SelectableText(review.hostEmail!),
            Text(
              !review.hostEmailVerified
                  ? 'Email verification required'
                  : 'Email verified',
            ),
            if (review.identityVerified != null)
              Text(
                review.identityVerified!
                    ? 'Host identity: verified'
                    : 'Host identity: review required',
              ),
            if (review.ownershipVerified != null)
              Text(
                review.ownershipVerified!
                    ? 'Lodging ownership and location: verified'
                    : 'Lodging ownership and location: review required',
              ),
            const SizedBox(height: 16),
            Text(
              review.publicationReady
                  ? 'Ready for listing approval'
                  : 'Before approving this lodging',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final requirement in review.requirements)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('• $requirement'),
              ),
            const SizedBox(height: 12),
            const Text(
              'Host identity and lodging ownership/location are separate checks. An owner identity statement alone does not verify this lodging. Review submitted evidence below, or use the super admin in-person review when available. For organization requirements, use the main verification queue.',
            ),
            if (review.publicationReady) ...[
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
    required this.reviewKey,
    required this.item,
    required this.deletions,
    required this.decisions,
    required this.ownSubmission,
    this.focusedOwner = false,
  });
  final AdminReviewKey reviewKey;
  final AdminReviewItem item;
  final bool deletions, ownSubmission, focusedOwner;
  final List<String> decisions;
  @override
  ConsumerState<_ReviewCard> createState() => _ReviewCardState();
}

class _ReviewCardState extends ConsumerState<_ReviewCard> {
  final _reason = TextEditingController();
  bool _reviewed = false, _location = false;

  AdminReviewController get _controller =>
      ref.read(adminReviewProvider(widget.reviewKey).notifier);

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _decide(String status) async {
    if (widget.deletions && status == 'approved') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Approve deletion?'),
          content: Text('Remove ${widget.item.targetLabel} from active use?'),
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
    final saved = await _controller.decide(
      widget.item,
      status,
      reason: _reason.text,
      locationConfirmed: _location,
    );
    if (!saved || !mounted) return;
    ScaffoldMessenger.of(context).showAppSnackBar(
      AppSnackBar.success(content: const Text('Decision saved.')),
    );
  }

  Future<void> _evidence(String documentId) async {
    final document = await _controller.evidence(widget.item, documentId);
    if (document == null || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                document.isImage ? 'Private identity evidence' : 'PDF evidence',
              ),
            ),
            if (document.isImage)
              Flexible(
                child: InteractiveViewer(child: Image.memory(document.bytes)),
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
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final provider = adminReviewProvider(widget.reviewKey);
    final busy = ref.watch(provider.select((state) => state.busy));
    final error = ref.watch(
      provider.select((state) => state.itemErrors[item.id]),
    );
    final decisions = widget.decisions;
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.deletions
                  ? item.targetLabel ?? item.kind
                  : widget.focusedOwner
                  ? 'Identity evidence'
                  : item.applicantName ?? 'Account ${item.submittedBy}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text('${item.kind} · ${item.statusLabel}'),
            if (item.verificationMethod == 'in_person')
              const Text('Verified through an in-person super admin review'),
            if (widget.deletions) Text('Requested by ${item.requester}'),
            if (!widget.focusedOwner && item.applicantEmail != null)
              Text(item.applicantEmail!),
            if (item.listingTitle != null) Text(item.listingTitle!),
            if (item.note != null) Text(item.note!),
            if (item.decisionReason != null)
              Text('Decision: ${item.decisionReason}'),
            if (!widget.deletions && !widget.ownSubmission)
              Wrap(
                spacing: 8,
                children: [
                  for (final entry in item.documents.indexed)
                    OutlinedButton.icon(
                      onPressed: busy ? null : () => _evidence(entry.$2),
                      icon: const Icon(Icons.description_outlined),
                      label: Text('Evidence ${entry.$1 + 1}'),
                    ),
                ],
              ),
            if (widget.ownSubmission)
              const Text(
                'A separate administrator must review your verification.',
              ),
            if (decisions.isNotEmpty) ...[
              const SizedBox(height: 12),
              if (!widget.deletions && decisions.contains('approved'))
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _reviewed,
                  onChanged: busy
                      ? null
                      : (value) => setState(() => _reviewed = value!),
                  title: const Text(
                    'I reviewed all identity/supporting evidence',
                  ),
                ),
              if (!widget.deletions &&
                  item.kind == 'ownership' &&
                  decisions.contains('approved'))
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _location,
                  onChanged: busy
                      ? null
                      : (value) => setState(() => _location = value!),
                  title: const Text('Listing location confirmed'),
                ),
              TextField(
                controller: _reason,
                enabled: !busy,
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
                          busy ||
                              !decisionReady(
                                next,
                                item,
                                deletions: widget.deletions,
                                reason: _reason.text,
                                evidenceReviewed: _reviewed,
                                locationConfirmed: _location,
                              )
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
            if (error != null) AppNotice.error(message: error),
          ],
        ),
      ),
    );
  }
}
