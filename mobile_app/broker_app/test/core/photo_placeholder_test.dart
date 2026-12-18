import 'package:broker_app/core/widgets/photo_placeholder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child, {bool reduceMotion = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: Scaffold(body: SizedBox(width: 300, height: 200, child: child)),
  ),
);

void main() {
  testWidgets('loading shows a sweep without any icon', (tester) async {
    await tester.pumpWidget(_host(const PhotoLoadingPlaceholder()));
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.byType(Icon), findsNothing);
    expect(find.bySemanticsLabel('Loading photo'), findsOneWidget);
    // The sweep keeps running while the photo loads.
    expect(tester.binding.hasScheduledFrame, isTrue);
  });

  testWidgets('the sweep stops by itself if a photo never arrives', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const PhotoLoadingPlaceholder()));
    await tester.pump(const Duration(seconds: 11));
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('loading holds still when motion is reduced', (tester) async {
    await tester.pumpWidget(
      _host(const PhotoLoadingPlaceholder(), reduceMotion: true),
    );
    await tester.pumpAndSettle();

    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(
      photoFadeIn(tester.element(find.byType(PhotoLoadingPlaceholder))),
      Duration.zero,
    );
  });

  testWidgets('a missing photo shows a muted icon and label', (tester) async {
    await tester.pumpWidget(
      _host(const PhotoUnavailable(label: 'Photo unavailable')),
    );

    expect(find.byIcon(Icons.photo_outlined), findsOneWidget);
    expect(find.text('Photo unavailable'), findsOneWidget);
  });

  testWidgets('frame builder shows the sweep until the first frame', (
    tester,
  ) async {
    const image = Text('photo');
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => photoFrameBuilder(context, image, null, false),
        ),
      ),
    );
    expect(find.byType(PhotoLoadingPlaceholder), findsOneWidget);

    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => photoFrameBuilder(context, image, 0, false),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PhotoLoadingPlaceholder), findsNothing);
    expect(find.text('photo'), findsOneWidget);

    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => photoFrameBuilder(context, image, 0, true),
        ),
      ),
    );
    expect(find.byType(AnimatedOpacity), findsNothing);
  });
}
