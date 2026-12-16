import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/admin_review.dart';

/// The applicant and listing context stay visible even without a submitted case.
class OwnerVerificationOverview extends StatelessWidget {
  const OwnerVerificationOverview({
    super.key,
    required this.review,
    this.identityStatus,
  });

  final OwnerReview review;
  final String? identityStatus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final name = review.ownerName.trim();
    final verified = review.ownerVerified;
    final blocker = review.reviewBlocker;
    final emailVerified = review.ownerEmailVerified;
    final location = [
      review.city,
      review.country,
    ].whereType<String>().where((part) => part.isNotEmpty).join(', ');
    final status = verified
        ? 'Verified owner'
        : switch (identityStatus) {
            null => 'No request yet',
            'pending' => 'Pending review',
            'under_review' => 'Under review',
            'approved' => 'Identity approved',
            'rejected' => 'Request rejected',
            'suspended' => 'Verification suspended',
            _ => 'New submission needed',
          };

    Widget detail(IconData icon, String label, String value) => Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: colors.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                SelectableText(value, style: theme.textTheme.bodyLarge),
              ],
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'One review. Every eligible property.',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Confirm the owner’s identity using their submitted evidence. Eligible pending properties are published automatically.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        Card(
          margin: EdgeInsets.zero,
          elevation: 0,
          color: colors.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: colors.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: colors.primaryContainer,
                      foregroundColor: colors.onPrimaryContainer,
                      child: Text(
                        name.isEmpty
                            ? '?'
                            : name.characters.first.toUpperCase(),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'PROPERTY OWNER',
                            style: theme.textTheme.labelSmall?.copyWith(
                              letterSpacing: 1.2,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            name.isEmpty ? 'Property owner' : name,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Chip(
                      avatar: Icon(
                        verified
                            ? Icons.verified_outlined
                            : Icons.shield_outlined,
                        size: 18,
                      ),
                      label: Text(status),
                    ),
                    Chip(
                      avatar: Icon(
                        emailVerified
                            ? Icons.mark_email_read_outlined
                            : Icons.mail_outline,
                        size: 18,
                      ),
                      label: Text(
                        emailVerified ? 'Email verified' : 'Email not verified',
                      ),
                    ),
                    if (review.ownerStatus != 'active')
                      Chip(label: Text('Account ${review.ownerStatus}')),
                  ],
                ),
                detail(
                  Icons.alternate_email,
                  'Email address',
                  review.ownerEmail ?? 'Not supplied',
                ),
                if (review.ownerPhone != null)
                  detail(
                    Icons.phone_outlined,
                    'Phone number',
                    review.ownerPhone!,
                  ),
                const Padding(
                  padding: EdgeInsets.only(top: 20),
                  child: Divider(height: 1),
                ),
                detail(
                  Icons.home_work_outlined,
                  'Linked property',
                  review.propertyTitle ?? 'Property',
                ),
                if (location.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(left: 32, top: 4),
                    child: Text(
                      location,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (verified || blocker != null || !emailVerified)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: verified
                  ? colors.primaryContainer
                  : colors.secondaryContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(
                  verified ? Icons.verified_user_outlined : Icons.info_outline,
                  color: verified
                      ? colors.onPrimaryContainer
                      : colors.onSecondaryContainer,
                ),
                const SizedBox(height: 12),
                Text(
                  verified
                      ? 'This owner is verified'
                      : identityStatus == null
                      ? 'Identity documents not submitted'
                      : 'Next step',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: verified
                        ? colors.onPrimaryContainer
                        : colors.onSecondaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  verified
                      ? 'Owner verification is complete. Other publication requirements, including listing allowances, still apply.'
                      : [
                          if (blocker != null) blocker,
                          if (!emailVerified)
                            'The owner must also verify their email before properties can be published.',
                        ].join('\n\n'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: verified
                        ? colors.onPrimaryContainer
                        : colors.onSecondaryContainer,
                  ),
                ),
                if (!verified && blocker != null && review.ownerId != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.copy_outlined),
                      label: const Text('Copy next steps'),
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(
                            text:
                                'Hello ${name.isEmpty ? 'property owner' : name}, regarding ${review.propertyTitle ?? 'your property'}: $blocker${emailVerified ? '' : ' Please also verify your email address.'}',
                          ),
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showAppSnackBar(
                            AppSnackBar.success(
                              content: const Text("Next steps copied."),
                            ),
                          );
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
