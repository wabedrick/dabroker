import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/admin_dashboard_provider.dart';

String adminError(Object error) {
  if (error is DioException && error.response?.data is Map) {
    return error.response!.data['message']?.toString() ??
        'The request could not be completed.';
  }
  return 'The request could not be completed. Please retry.';
}

Future<void> requestAdminDeletion(
  BuildContext context,
  String kind,
  String key,
  String label,
) async {
  final sent = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _DeletionDialog(kind: kind, targetKey: key, label: label),
  );
  if (sent == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Deletion requested. Awaiting super-admin approval.'),
      ),
    );
  }
}

class _DeletionDialog extends ConsumerStatefulWidget {
  const _DeletionDialog({
    required this.kind,
    required this.targetKey,
    required this.label,
  });
  final String kind, targetKey, label;
  @override
  ConsumerState<_DeletionDialog> createState() => _DeletionDialogState();
}

class _DeletionDialogState extends ConsumerState<_DeletionDialog> {
  final _reason = TextEditingController();
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: const Text('Request deletion'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.label),
            const SizedBox(height: 12),
            const Text(
              'The record stays available until a super admin approves this request.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _reason,
              enabled: !_busy,
              maxLength: 1000,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Reason (at least 5 characters)',
              ),
              onChanged: (_) => setState(() {}),
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy || _reason.text.trim().length < 5
              ? null
              : () async {
                  setState(() {
                    _busy = true;
                    _error = null;
                  });
                  try {
                    await ref
                        .read(adminRepositoryProvider)
                        .requestDeletion(
                          widget.kind,
                          widget.targetKey,
                          _reason.text.trim(),
                        );
                    if (context.mounted) Navigator.pop(context, true);
                  } catch (error) {
                    if (mounted)
                      setState(() {
                        _busy = false;
                        _error = adminError(error);
                      });
                  }
                },
          child: Text(_busy ? 'Submitting…' : 'Submit request'),
        ),
      ],
    ),
  );
}
