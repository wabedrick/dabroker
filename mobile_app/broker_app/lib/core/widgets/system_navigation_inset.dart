import 'package:flutter/material.dart';

/// Keeps pages above the phone's own navigation buttons.
///
/// Android 15 and later draw apps behind them, which would hide the last
/// button of a page. Older versions already keep them apart and report no
/// inset, so nothing changes there. The strip continues the tab bar's colour.
class SystemNavigationInset extends StatelessWidget {
  const SystemNavigationInset({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (theme.platform != TargetPlatform.android) return child;
    return ColoredBox(
      color:
          theme.navigationBarTheme.backgroundColor ?? theme.colorScheme.surface,
      // The inset is zero while the keyboard is open, because the keyboard
      // covers the buttons and pages already move above it.
      child: SafeArea(top: false, left: false, right: false, child: child),
    );
  }
}
