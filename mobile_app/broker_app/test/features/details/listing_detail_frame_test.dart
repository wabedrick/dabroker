import 'package:broker_app/core/theme/app_theme.dart';
import 'package:broker_app/core/widgets/listing_detail_gallery.dart';
import 'package:broker_app/core/widgets/listing_detail_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Photos of an empty address draw the "No photos yet" panel, so no picture
/// is downloaded here.
Future<void> _open(
  WidgetTester tester, {
  Size size = const Size(360, 720),
  bool photos = true,
  Brightness brightness = Brightness.light,
  Future<void> Function()? onRefresh,
  VoidCallback? onAction,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 28);
  tester.view.viewPadding = const FakeViewPadding(top: 28);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: const Scaffold(body: Text('Results')),
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .push(
        MaterialPageRoute<void>(
          builder: (_) => ListingDetailScaffold(
            title: 'Lakeside lodge',
            hasPhotos: photos,
            onRefresh: onRefresh,
            actions: [
              ListingBarButton(
                child: IconButton(
                  tooltip: 'Save listing',
                  onPressed: onAction ?? () {},
                  icon: const Icon(Icons.favorite_border),
                ),
              ),
            ],
            body: (height) => ListView(
              padding: EdgeInsets.zero,
              children: [
                ListingDetailGallery(
                  images: photos ? const ['', ''] : const [],
                  heroTag: 'photo',
                  height: height,
                ),
                const Text('Entebbe'),
                const SizedBox(height: 2000),
              ],
            ),
          ),
        ),
      );
  await tester.pumpAndSettle();
}

Brightness? _clockIcons(WidgetTester tester) => tester
    .widget<AppBar>(find.byType(AppBar))
    .systemOverlayStyle
    ?.statusBarIconBrightness;

void main() {
  testWidgets('the photo starts at the top of the screen under the buttons', (
    tester,
  ) async {
    var saved = 0;
    await _open(tester, onAction: () => saved++);
    final photo = tester.getRect(find.byType(ListingDetailGallery));
    expect(photo.topLeft, Offset.zero);
    expect(photo.width, 360);
    expect(photo.height, 360 * 3 / 4 + 28);
    // Buttons sit on the photo, clear of the clock.
    expect(tester.getRect(find.byType(BackButton)).top, greaterThan(27));
    expect(photo.contains(tester.getCenter(find.byType(BackButton))), isTrue);
    expect(find.text('Lakeside lodge'), findsNothing);

    await tester.tap(find.byTooltip('Save listing'));
    expect(saved, 1);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Results'), findsOneWidget);
  });

  testWidgets('the title bar takes over after the photo and gives way again', (
    tester,
  ) async {
    await _open(tester);
    expect(_clockIcons(tester), Brightness.light);

    // Swiping between photos is not scrolling the page.
    await tester.drag(find.byType(PageView), const Offset(-320, 0));
    await tester.pumpAndSettle();
    expect(find.text('2 / 2 photos'), findsOneWidget);
    expect(find.text('Lakeside lodge'), findsNothing);

    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.text('Lakeside lodge'), findsOneWidget);
    expect(_clockIcons(tester), Brightness.dark);

    await tester.drag(find.byType(ListView), const Offset(0, 900));
    await tester.pumpAndSettle();
    expect(find.text('Lakeside lodge'), findsNothing);
    expect(_clockIcons(tester), Brightness.light);
  });

  for (final brightness in Brightness.values) {
    testWidgets('without photos the clock suits the $brightness panel', (
      tester,
    ) async {
      await _open(tester, photos: false, brightness: brightness);
      final page = ThemeData(brightness: brightness);
      expect(
        _clockIcons(tester),
        AppTheme.systemBars(page).statusBarIconBrightness,
      );
      expect(find.text('No photos yet'), findsOneWidget);
    });
  }

  for (final size in const [Size(320, 320), Size(720, 360), Size(1280, 800)]) {
    testWidgets('the photo leaves room for the title at $size', (tester) async {
      await _open(tester, size: size);
      final height = tester.getSize(find.byType(ListingDetailGallery)).height;
      expect(height, lessThanOrEqualTo(size.height * .6));
      expect(find.text('Entebbe').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('pulling down refreshes below the buttons', (tester) async {
    var refreshes = 0;
    await _open(tester, onRefresh: () async => refreshes++);
    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(refreshes, 1);
    expect(
      tester.widget<RefreshIndicator>(find.byType(RefreshIndicator)).edgeOffset,
      28 + kToolbarHeight,
    );
  });
}
