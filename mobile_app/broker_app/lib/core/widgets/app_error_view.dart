import 'package:flutter/material.dart';
import '../utils/api_error_handler.dart';
import 'app_feedback.dart';

class AppErrorView extends StatelessWidget {
  const AppErrorView({
    super.key,
    required this.error,
    required this.onRetry,
    this.retryLabel,
  });
  final String error;
  final VoidCallback onRetry;
  final String? retryLabel;
  @override
  Widget build(BuildContext context) {
    final message = ApiErrorHandler.getErrorMessage(error);
    final lower = message.toLowerCase();
    final title = lower.contains('timed out') || lower.contains('timeout')
        ? 'Request timed out'
        : lower.contains('connection') ||
              lower.contains('offline') ||
              lower.contains('internet')
        ? 'Connection unavailable'
        : 'Could not load this page';
    return Center(
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: AppNotice.error(
                title: title,
                message: message,
                onAction: onRetry,
                actionLabel: retryLabel ?? 'Try again',
              ),
            ),
          ),
        ),
      ),
    );
  }
}
