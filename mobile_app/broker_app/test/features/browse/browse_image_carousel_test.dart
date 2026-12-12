import 'package:broker_app/core/widgets/browse_listing_card.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const images = [
    'https://example.test/first.png',
    'https://example.test/second.png',
  ];
  Future<void> open(
    WidgetTester tester, {
    double density = 1,
    List<String> urls = images,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(devicePixelRatio: density),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                child: BrowseImageCarousel(images: urls),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets(
    'decode follows physical slot width and scales for dense screens',
    (tester) async {
      await open(tester);
      final small = tester
          .widget<CachedNetworkImage>(find.byType(CachedNetworkImage).first)
          .memCacheWidth!;
      expect(small, inInclusiveRange(320, 448));
      await open(tester, density: 3);
      final dense = tester
          .widget<CachedNetworkImage>(find.byType(CachedNetworkImage).first)
          .memCacheWidth!;
      expect(dense, inInclusiveRange(960, 1088));
    },
  );

  testWidgets(
    'swiping updates only the counter and gallery changes reset the page',
    (tester) async {
      await open(tester);
      final pager = tester.widget<PageView>(find.byType(PageView));
      await tester.drag(find.byType(PageView), const Offset(-320, 0));
      await tester.pumpAndSettle();
      expect(find.text('2/2'), findsOneWidget);
      expect(
        identical(pager, tester.widget<PageView>(find.byType(PageView))),
        isTrue,
      );
      await open(
        tester,
        urls: const [
          'https://example.test/new-first.png',
          'https://example.test/new-second.png',
        ],
      );
      await tester.pumpAndSettle();
      expect(find.text('1/2'), findsOneWidget);
      expect(
        tester
            .state<ScrollableState>(
              find.descendant(
                of: find.byType(PageView),
                matching: find.byType(Scrollable),
              ),
            )
            .position
            .pixels,
        0,
      );
    },
  );
}
