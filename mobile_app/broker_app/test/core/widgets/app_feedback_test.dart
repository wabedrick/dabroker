import 'package:broker_app/core/theme/app_theme.dart';
import 'package:broker_app/core/widgets/app_error_view.dart';
import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double contrast(Color first, Color second) {
  final a = first.computeLuminance(), b = second.computeLuminance();
  return ((a > b ? a : b) + .05) / ((a > b ? b : a) + .05);
}

void main() {
  for (final brightness in Brightness.values) {
    for (final tone in FeedbackTone.values) {
      test('$tone foreground contrast is at least 4.5:1 in $brightness', () {
        final palette = FeedbackPalette.resolve(brightness, tone);
        expect(
          contrast(palette.background, palette.foreground),
          greaterThanOrEqualTo(4.5),
        );
      });
    }
    test('message text and actions have readable contrast in $brightness', () {
      final scheme = ColorScheme.fromSeed(
        seedColor: const Color(0xff0b8a6e),
        brightness: brightness,
      );
      final theme = AppTheme.feedbackSnackBarTheme(scheme);
      expect(
        contrast(theme.backgroundColor!, theme.contentTextStyle!.color!),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(theme.backgroundColor!, theme.actionTextColor!),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(theme.backgroundColor!, theme.closeIconColor!),
        greaterThanOrEqualTo(3),
      );
    });
    testWidgets('long actionable feedback fits a short screen in $brightness', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 420);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final messenger = GlobalKey<ScaffoldMessengerState>();
      var retried = 0;
      final scheme = ColorScheme.fromSeed(
        seedColor: Colors.teal,
        brightness: brightness,
      );
      await tester.pumpWidget(
        MaterialApp(
          scaffoldMessengerKey: messenger,
          theme: ThemeData(
            brightness: brightness,
            snackBarTheme: AppTheme.feedbackSnackBarTheme(scheme),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(2),
              viewInsets: const EdgeInsets.only(bottom: 100),
            ),
            child: child!,
          ),
          home: const Scaffold(body: Text('Content stays available')),
        ),
      );
      messenger.currentState!.showAppSnackBar(
        AppSnackBar.error(
          content: Text(
            List.filled(
              12,
              'Review the required evidence before approving this listing.',
            ).join('\n'),
          ),
          action: SnackBarAction(label: 'Retry', onPressed: () => retried++),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Close'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(retried, 1);
      expect(tester.takeException(), isNull);
    });
    testWidgets('persistent failures retain details and retry in $brightness', (
      tester,
    ) async {
      var attempts = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Scaffold(
            body: AppErrorView(
              error: 'The request timed out.',
              onRetry: () => attempts++,
            ),
          ),
        ),
      );
      expect(find.text('Request timed out'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      expect(attempts, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'obsolete queued notices are replaced and current feedback is dismissible',
    (tester) async {
      final messenger = GlobalKey<ScaffoldMessengerState>();
      await tester.pumpWidget(
        MaterialApp(
          scaffoldMessengerKey: messenger,
          home: const Scaffold(body: Text('Page')),
        ),
      );
      messenger.currentState!.showAppSnackBar(
        AppSnackBar.success(content: const Text('First update')),
      );
      await tester.pumpAndSettle();
      messenger.currentState!.showAppSnackBar(
        AppSnackBar.info(content: const Text('Queued update')),
      );
      messenger.currentState!.showAppSnackBar(
        AppSnackBar.error(content: const Text('Current update')),
      );
      await tester.pumpAndSettle();
      expect(find.text('First update'), findsNothing);
      expect(find.text('Queued update'), findsNothing);
      expect(find.text('Current update'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Current update'), findsNothing);
    },
  );

  testWidgets(
    'errors are announced as live feedback and do not expose diagnostics',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AppNotice.error(
              message: 'SQLSTATE[42S02]: credentials should not appear here',
            ),
          ),
        ),
      );
      expect(find.textContaining('SQLSTATE'), findsNothing);
      expect(
        find.text('Could not complete the request. Please try again.'),
        findsOneWidget,
      );
      expect(
        tester
            .getSemantics(find.byType(AppNotice))
            .flagsCollection
            .isLiveRegion,
        isTrue,
      );
      semantics.dispose();
    },
  );
}
