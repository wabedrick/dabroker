import 'package:broker_app/core/auth/administration_access.dart';
import 'package:broker_app/core/utils/image_helper.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:broker_app/core/widgets/photo_placeholder.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../models/content_report.dart';
import '../providers/content_reports_provider.dart';
import '../widgets/admin_access_denied.dart';

/// Where staff review what people reported and act on it.
class ContentReportsScreen extends ConsumerWidget {
  const ContentReportsScreen({super.key, this.reportId});

  /// Shows only this report, when opened from a notification.
  final String? reportId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!canAccessAdministration(ref.watch(authStateProvider).user)) {
      return const AdminAccessDenied();
    }
    final provider = contentReportsProvider(reportId);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    return Scaffold(
      appBar: AppBar(title: Text(reportId == null ? 'Reports' : 'Report')),
      body: RefreshIndicator(
        onRefresh: controller.refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            if (reportId == null)
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Open')),
                  ButtonSegment(value: true, label: Text('Closed')),
                ],
                selected: {state.closed},
                onSelectionChanged: (value) =>
                    controller.show(closed: value.single),
              ),
            const SizedBox(height: 16),
            if (state.error case final error?)
              AppNotice.error(
                message: error,
                actionLabel: 'Retry',
                onAction: controller.refresh,
              )
            else if (state.reports.isEmpty && !state.loading)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  reportId != null
                      ? 'This report no longer exists.'
                      : state.closed
                      ? 'No closed reports.'
                      : 'Nothing is waiting for review.',
                  textAlign: TextAlign.center,
                ),
              ),
            for (final report in state.reports)
              _ReportCard(
                key: ValueKey(report.id),
                report: report,
                onReview: () => showDialog<void>(
                  context: context,
                  builder: (_) => _DecisionDialog(
                    report: report,
                    submit: (decision, resolution) =>
                        controller.decide(report, decision, resolution),
                  ),
                ),
              ),
            if (state.loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (state.hasMore)
              TextButton(
                onPressed: controller.more,
                child: const Text('Show more'),
              ),
          ],
        ),
      ),
    );
  }
}

String _words(String value) {
  final words = value.replaceAll('_', ' ');
  return words.isEmpty ? '' : words[0].toUpperCase() + words.substring(1);
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({super.key, required this.report, required this.onReview});

  final ContentReport report;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final author = report.author;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${_words(report.subjectType)} · ${_words(report.reason)}',
              style: text.titleMedium,
            ),
            Text(
              [
                _words(report.status),
                if (report.createdAt != null)
                  DateFormat.yMMMd().add_Hm().format(
                    report.createdAt!.toLocal(),
                  ),
                'by ${report.reporter ?? 'a deleted account'}',
              ].join(' · '),
              style: text.bodySmall,
            ),
            if (report.details?.isNotEmpty == true) ...[
              const SizedBox(height: 12),
              Text('“${report.details}”'),
            ],
            const Divider(height: 24),
            if (report.imageUrl case final url?)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SizedBox(
                  height: 160,
                  child: CachedNetworkImage(
                    imageUrl: ImageHelper.fixUrl(url),
                    memCacheWidth: 1080,
                    fit: BoxFit.contain,
                    errorWidget: (_, _, _) =>
                        const PhotoUnavailable(label: 'Photo unavailable'),
                  ),
                ),
              ),
            if (report.title != null)
              Text(report.title!, style: text.titleSmall),
            if (report.text != null)
              Text(report.text!, maxLines: 8, overflow: TextOverflow.ellipsis),
            if (author != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Posted by ${author.name} (${author.status})'
                  '${author.reports > 1 ? ' · ${author.reports} reports' : ''}',
                  style: text.bodySmall,
                ),
              ),
            const SizedBox(height: 12),
            if (report.closed)
              Text(
                [
                  if (report.reviewer != null) 'Closed by ${report.reviewer}',
                  if (report.actionTaken != null &&
                      report.actionTaken != 'none')
                    _words(report.actionTaken!),
                  ?report.resolution,
                ].join(' · '),
              )
            else
              FilledButton(onPressed: onReview, child: const Text('Review')),
          ],
        ),
      ),
    );
  }
}

class _DecisionDialog extends StatefulWidget {
  const _DecisionDialog({required this.report, required this.submit});

  final ContentReport report;
  final Future<String?> Function(ReportDecision decision, String resolution)
  submit;

  @override
  State<_DecisionDialog> createState() => _DecisionDialogState();
}

class _DecisionDialogState extends State<_DecisionDialog> {
  final _resolution = TextEditingController();
  ReportDecision? _decision;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _resolution.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.submit(_decision!, _resolution.text.trim());
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // For a report about a person, their content is their photo and bio.
    final person = widget.report.subjectType == 'user';
    String label(ReportDecision choice) => person
        ? choice.label.replaceFirst('the content', 'their photo and bio')
        : choice.label;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: const Text('Review report'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioGroup<ReportDecision>(
              groupValue: _decision,
              onChanged: (value) {
                if (!_busy) setState(() => _decision = value);
              },
              child: Column(
                children: [
                  for (final choice in ReportDecision.values)
                    RadioListTile<ReportDecision>(
                      value: choice,
                      contentPadding: EdgeInsets.zero,
                      title: Text(label(choice)),
                    ),
                ],
              ),
            ),
            if (_decision?.closes ?? false)
              TextField(
                controller: _resolution,
                readOnly: _busy,
                maxLength: 1000,
                minLines: 2,
                maxLines: 4,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Reason for this decision',
                ),
              ),
            if (_error case final error?) AppNotice.error(message: error),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed:
                _busy ||
                    _decision == null ||
                    (_decision!.closes && _resolution.text.trim().isEmpty)
                ? null
                : _submit,
            child: Text(_busy ? 'Saving…' : 'Save decision'),
          ),
        ],
      ),
    );
  }
}
