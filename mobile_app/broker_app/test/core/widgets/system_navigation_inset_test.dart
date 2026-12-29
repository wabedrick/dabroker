import 'package:broker_app/core/widgets/system_navigation_inset.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Android 15 and later draw apps behind the phone's navigation buttons.
void main() {
  const height = 800.0;
  const buttons = 48.0;
  const keyboard = 300.0;

  Future<void> open(
    WidgetTester tester, {
    double navigation = buttons,
    double keyboardHeight = 0,
    TargetPlatform platform = TargetPlatform.android,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, height);
    tester.view.viewPadding = FakeViewPadding(top: 28, bottom: navigation);
    tester.view.padding = FakeViewPadding(
      top: 28,
      bottom: keyboardHeight > 0 ? 0 : navigation,
    );
    tester.view.viewInsets = FakeViewPadding(bottom: keyboardHeight);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: platform),
        builder: (context, child) => SystemNavigationInset(child: child!),
        home: Scaffold(
          appBar: AppBar(title: const Text('Page')),
          // Fixed padding turns off a list's own inset, as many pages do.
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const SizedBox(height: 1000),
              const TextField(),
              FilledButton(onPressed: () {}, child: const Text('Save')),
            ],
          ),
        ),
      ),
    );
    await tester.scrollUntilVisible(find.text('Save'), 300);
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
  }

  double bottomOf(WidgetTester tester) =>
      tester.getBottomLeft(find.byType(FilledButton)).dy;

  testWidgets('the last button stays above the navigation buttons', (
    tester,
  ) async {
    await open(tester);
    expect(bottomOf(tester), lessThanOrEqualTo(height - buttons - 16));
    // The status bar is still handled by the page itself.
    expect(tester.getTopLeft(find.byType(AppBar)).dy, 0);
  });

  testWidgets('the last button stays just above the keyboard', (tester) async {
    await open(tester, keyboardHeight: keyboard);
    expect(bottomOf(tester), height - keyboard - 16);
  });

  for (final (name, navigation, platform) in const [
    ('older Android phones', 0.0, TargetPlatform.android),
    ('iPhones', 34.0, TargetPlatform.iOS),
  ]) {
    testWidgets('$name are unchanged', (tester) async {
      await open(tester, navigation: navigation, platform: platform);
      expect(tester.getSize(find.byType(Scaffold)).height, height);
    });
  }
}
