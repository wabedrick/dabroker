import 'package:broker_app/core/widgets/listing_detail_gallery.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _images = [
  'https://example.test/a.png',
  'https://example.test/b.png',
  'https://example.test/c.png',
];

void main() {
  Future<void> open(
    WidgetTester tester, {
    double density = 1,
    List<String> images = _images,
  }) async {
    tester.view.physicalSize = Size(320 * density, 800 * density);
    tester.view.devicePixelRatio = density;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: ListingDetailGallery(
              images: images,
              heroTag: 'detail-fixture',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('inline detail photos decode for the physical display slot', (
    tester,
  ) async {
    await open(tester);
    expect(
      tester
          .widget<CachedNetworkImage>(find.byType(CachedNetworkImage).first)
          .memCacheWidth,
      inInclusiveRange(320, 448),
    );
    await open(tester, density: 3);
    expect(
      tester
          .widget<CachedNetworkImage>(find.byType(CachedNetworkImage).first)
          .memCacheWidth,
      inInclusiveRange(960, 1088),
    );
  });

  testWidgets('detail swipes leave the pager widget intact', (tester) async {
    await open(tester);
    final pager = tester.widget<PageView>(find.byType(PageView));
    await tester.drag(find.byType(PageView), const Offset(-320, 0));
    await tester.pumpAndSettle();
    expect(find.text('2 / 3 photos'), findsOneWidget);
    expect(
      identical(pager, tester.widget<PageView>(find.byType(PageView))),
      isTrue,
    );
  });

  testWidgets('closing full screen keeps the last viewed photo selected', (
    tester,
  ) async {
    await open(tester, images: const ['', '', '']);
    await tester.tap(find.text('1 / 3 photos'));
    await tester.pumpAndSettle();
    final pager = tester.widget<PageView>(find.byType(PageView).last);
    await tester.drag(find.byType(PageView).last, const Offset(-320, 0));
    await tester.pumpAndSettle();
    expect(find.text('Photo 2 of 3'), findsOneWidget);
    expect(
      identical(pager, tester.widget<PageView>(find.byType(PageView).last)),
      isTrue,
    );
    await tester.tap(find.byTooltip('Close photos'));
    await tester.pumpAndSettle();
    expect(find.text('2 / 3 photos'), findsOneWidget);
  });

  testWidgets('equivalent photos keep position and replaced photos reset it', (
    tester,
  ) async {
    await open(tester);
    await tester.drag(find.byType(PageView), const Offset(-320, 0));
    await tester.pumpAndSettle();
    await open(tester, images: List.of(_images));
    expect(find.text('2 / 3 photos'), findsOneWidget);
    await open(tester, images: [_images.last]);
    expect(find.text('1 / 1 photos'), findsOneWidget);
    expect(tester.widget<PageView>(find.byType(PageView)).controller!.page, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('full screen retains higher resolution for pinch zoom', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('1 / 3 photos'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CachedNetworkImage>(find.byType(CachedNetworkImage).last)
          .memCacheWidth,
      1600,
    );
    expect(
      tester
          .widget<InteractiveViewer>(find.byType(InteractiveViewer).first)
          .maxScale,
      4,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('1 / 3 photos'), findsOneWidget);
  });
}
