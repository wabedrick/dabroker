import 'package:flutter/material.dart';
import 'app_feedback.dart';
import '../utils/api_error_handler.dart';

class MarketplaceStatusView extends StatelessWidget {
  const MarketplaceStatusView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.onRetry,
    this.action,
    this.tone = FeedbackTone.info,
  });
  final IconData icon;
  final String title, message;
  final VoidCallback? onRetry;
  final Widget? action;
  final FeedbackTone tone;
  @override
  Widget build(BuildContext context) => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
    children: [
      Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: FeedbackPalette.resolve(
              Theme.of(context).brightness,
              tone,
            ).background,
            shape: BoxShape.circle,
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Icon(
              icon,
              size: 36,
              color: FeedbackPalette.resolve(
                Theme.of(context).brightness,
                tone,
              ).foreground,
            ),
          ),
        ),
      ),
      const SizedBox(height: 20),
      Text(
        title,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 12),
      Text(
        tone == FeedbackTone.error
            ? ApiErrorHandler.getErrorMessage(message)
            : message,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      if (action != null)
        Padding(
          padding: const EdgeInsets.only(top: 20),
          child: Center(child: action),
        ),
      if (onRetry != null)
        Padding(
          padding: const EdgeInsets.only(top: 20),
          child: Center(
            child: OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ),
        ),
    ],
  );
}
