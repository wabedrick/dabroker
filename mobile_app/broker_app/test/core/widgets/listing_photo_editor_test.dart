import 'package:broker_app/core/models/listing_photo_draft.dart';
import 'package:broker_app/core/widgets/listing_photo_editor.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> open(
    WidgetTester tester,
    ListingPhotoDraft draft, {
    double scale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = const Size(960, 1800);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.teal,
            brightness: brightness,
          ),
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ListingPhotoEditor(draft: draft, onAdd: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'cover and removal choices update the draft without deleting saved files',
    (tester) async {
      final draft = ListingPhotoDraft(
        existing: const [
          PhotoReceipt('a', 'https://example.test/a.jpg'),
          PhotoReceipt('b', 'https://example.test/b.jpg'),
        ],
      )..supportOrdering(true);
      addTearDown(draft.dispose);
      await open(tester, draft);
      await tester.tap(find.byTooltip('Photo 2 options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Make cover photo'));
      await tester.pumpAndSettle();
      expect(draft.items.first.mediaId, 'b');
      await tester.tap(find.byTooltip('Photo 2 options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove photo'));
      await tester.pumpAndSettle();
      expect(draft.items, hasLength(1));
      expect(draft.items.first.mediaId, 'b');
      expect(find.text('Cover photo'), findsOneWidget);
    },
  );
  for (final brightness in Brightness.values) {
    testWidgets(
      'photo list fits large text and lazily builds thumbnails in $brightness',
      (tester) async {
        final draft = ListingPhotoDraft(
          existing: List.generate(
            60,
            (i) => PhotoReceipt('$i', 'https://example.test/$i.jpg'),
          ),
        )..supportOrdering(true);
        addTearDown(draft.dispose);
        await open(tester, draft, scale: 2, brightness: brightness);
        expect(tester.takeException(), isNull);
        expect(find.byType(CachedNetworkImage).evaluate().length, lessThan(10));
        final image = tester.widget<CachedNetworkImage>(
          find.byType(CachedNetworkImage).first,
        );
        expect(image.memCacheWidth, 240);
        expect(image.memCacheHeight, isNull);
        expect(find.text('Photo 60'), findsNothing);
      },
    );
  }
  testWidgets('legacy photos without IDs remain visible and read-only', (
    tester,
  ) async {
    final draft = ListingPhotoDraft(
      existing: const [PhotoReceipt('', 'https://example.test/legacy.jpg')],
    )..supportOrdering(true);
    addTearDown(draft.dispose);
    await open(tester, draft);
    expect(find.text('Cover photo'), findsOneWidget);
    expect(draft.canArrange, isFalse);
    draft.remove(draft.items.first);
    expect(draft.items, hasLength(1));
  });
}
