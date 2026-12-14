import 'package:flutter/material.dart';
import '../utils/api_error_handler.dart';

enum FeedbackTone { success, error, warning, info }

/// Status colour is paired with a distinct icon and an accessible label.
class FeedbackPalette {
  const FeedbackPalette(this.background, this.foreground);
  final Color background, foreground;
  static FeedbackPalette resolve(Brightness brightness, FeedbackTone tone) {
    final dark = brightness == Brightness.dark;
    return switch (tone) {
      FeedbackTone.success =>
        dark
            ? const FeedbackPalette(Color(0xFF173D30), Color(0xFFB8EBD1))
            : const FeedbackPalette(Color(0xFFE7F4EC), Color(0xFF175537)),
      FeedbackTone.error =>
        dark
            ? const FeedbackPalette(Color(0xFF482729), Color(0xFFFFDAD6))
            : const FeedbackPalette(Color(0xFFFFEEEC), Color(0xFF8C252A)),
      FeedbackTone.warning =>
        dark
            ? const FeedbackPalette(Color(0xFF40331B), Color(0xFFFFDFA0))
            : const FeedbackPalette(Color(0xFFFFF4DE), Color(0xFF714A00)),
      FeedbackTone.info =>
        dark
            ? const FeedbackPalette(Color(0xFF243744), Color(0xFFCBE4F5))
            : const FeedbackPalette(Color(0xFFEDF3F8), Color(0xFF294D67)),
    };
  }
}

extension on FeedbackTone {
  IconData get icon => switch (this) {
    FeedbackTone.success => Icons.check_circle_outline,
    FeedbackTone.error => Icons.error_outline,
    FeedbackTone.warning => Icons.warning_amber_rounded,
    FeedbackTone.info => Icons.info_outline,
  };
  String get label => switch (this) {
    FeedbackTone.success => 'Success',
    FeedbackTone.error => 'Error',
    FeedbackTone.warning => 'Attention',
    FeedbackTone.info => 'Information',
  };
}

abstract final class AppSnackBar {
  static SnackBar success({
    required Widget content,
    SnackBarAction? action,
    Duration? duration,
  }) => _build(FeedbackTone.success, content, action, duration);
  static SnackBar error({
    required Widget content,
    SnackBarAction? action,
    Duration? duration,
  }) => _build(FeedbackTone.error, content, action, duration);
  static SnackBar warning({
    required Widget content,
    SnackBarAction? action,
    Duration? duration,
  }) => _build(FeedbackTone.warning, content, action, duration);
  static SnackBar info({
    required Widget content,
    SnackBarAction? action,
    Duration? duration,
  }) => _build(FeedbackTone.info, content, action, duration);

  static SnackBar _build(
    FeedbackTone tone,
    Widget content,
    SnackBarAction? action,
    Duration? duration,
  ) => SnackBar(
    content: _FeedbackContent(
      tone: tone,
      content: content,
      hasAction: action != null,
    ),
    action: action,
    duration:
        duration ??
        Duration(
          seconds: tone == FeedbackTone.error
              ? 8
              : tone == FeedbackTone.warning
              ? 6
              : 4,
        ),
    behavior: SnackBarBehavior.floating,
    showCloseIcon: true,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    elevation: 2,
  );
}

/// Replace obsolete queued notices while keeping the framework's action,
/// screen-reader timeout and dismissal behaviour.
extension AppFeedbackMessenger on ScaffoldMessengerState {
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showAppSnackBar(
    SnackBar snackBar,
  ) {
    clearSnackBars();
    return showSnackBar(snackBar);
  }
}

class _FeedbackContent extends StatelessWidget {
  const _FeedbackContent({
    required this.tone,
    required this.content,
    required this.hasAction,
  });
  final FeedbackTone tone;
  final Widget content;
  final bool hasAction;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final availableHeight =
        media.size.height - media.viewInsets.bottom - media.padding.vertical;
    final palette = FeedbackPalette.resolve(theme.brightness, tone);
    final foreground =
        theme.snackBarTheme.contentTextStyle?.color ??
        theme.colorScheme.onInverseSurface;
    final text = content is Text ? content as Text : null;
    final body = text?.data == null
        ? content
        : Text(
            tone == FeedbackTone.error
                ? ApiErrorHandler.getErrorMessage(text!.data!)
                : text!.data!,
            semanticsLabel: text.semanticsLabel,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: foreground,
              height: 1.4,
              fontWeight: FontWeight.w500,
            ),
          );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: palette.background,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(
              tone.icon,
              size: 20,
              color: palette.foreground,
              semanticLabel: tone.label,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: (availableHeight - (hasAction ? 160 : 104)).clamp(
                24,
                200,
              ),
            ),
            child: SingleChildScrollView(child: body),
          ),
        ),
      ],
    );
  }
}

/// Persistent feedback for failed loads, validation and uncertain operations.
/// An action is explicit: this widget never retries or changes application state.
class AppNotice extends StatelessWidget {
  const AppNotice({
    super.key,
    required this.message,
    this.tone = FeedbackTone.info,
    this.title,
    this.actionLabel,
    this.onAction,
  });
  const AppNotice.error({
    super.key,
    required this.message,
    this.title,
    this.actionLabel,
    this.onAction,
  }) : tone = FeedbackTone.error;
  const AppNotice.warning({
    super.key,
    required this.message,
    this.title,
    this.actionLabel,
    this.onAction,
  }) : tone = FeedbackTone.warning;
  const AppNotice.success({
    super.key,
    required this.message,
    this.title,
    this.actionLabel,
    this.onAction,
  }) : tone = FeedbackTone.success;
  final String message;
  final FeedbackTone tone;
  final String? title, actionLabel;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = FeedbackPalette.resolve(theme.brightness, tone);
    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.background,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                tone.icon,
                color: palette.foreground,
                semanticLabel: tone.label,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (title != null) ...[
                      Text(
                        title!,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: palette.foreground,
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    Text(
                      tone == FeedbackTone.error
                          ? ApiErrorHandler.getErrorMessage(message)
                          : message,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: palette.foreground,
                        height: 1.4,
                      ),
                    ),
                    if (onAction != null && actionLabel != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton(
                            onPressed: onAction,
                            style: TextButton.styleFrom(
                              foregroundColor: palette.foreground,
                            ),
                            child: Text(actionLabel!),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
