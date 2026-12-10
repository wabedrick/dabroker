import 'package:broker_app/features/properties/widgets/property_contact_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 360.0, 600.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'price and contact actions fit width $width at text scale $scale',
        (tester) async {
          tester.view.physicalSize = Size(width, 700);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          var contacted = 0;
          var visited = 0;
          var saved = 0;
          var whatsApp = 0;
          await tester.pumpWidget(
            MaterialApp(
              theme: scale == 1 ? ThemeData.light() : ThemeData.dark(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: const Text('Property details'),
                bottomNavigationBar: PropertyContactBar(
                  price: 'UGX 9,999,999,999,999 / month',
                  priceLabel: 'Monthly rent',
                  isFavorite: false,
                  isSaving: false,
                  isContacting: false,
                  onFavorite: () => saved++,
                  onVisit: () => visited++,
                  onContact: () => contacted++,
                  onWhatsApp: () => whatsApp++,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.ensureVisible(find.text('Contact'));
          await tester.tap(find.text('Contact'));
          await tester.ensureVisible(find.text('Visit'));
          await tester.tap(find.text('Visit'));
          await tester.ensureVisible(find.byTooltip('Save property'));
          await tester.tap(find.byTooltip('Save property'));
          await tester.ensureVisible(
            find.byTooltip('Contact the owner on WhatsApp'),
          );
          await tester.tap(find.byTooltip('Contact the owner on WhatsApp'));
          expect([contacted, visited, saved, whatsApp], [1, 1, 1, 1]);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'contact remains accessible without a phone number in a short viewport',
    (tester) async {
      tester.view.physicalSize = const Size(320, 320);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var contacted = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: PropertyContactBar(
              price: 'Contact for price',
              priceLabel: 'Asking price',
              isFavorite: false,
              isSaving: false,
              isContacting: false,
              onFavorite: () {},
              onVisit: () {},
              onContact: () => contacted = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Contact the owner on WhatsApp'), findsNothing);
      await tester.ensureVisible(find.text('Contact'));
      await tester.tap(find.text('Contact'));
      expect(contacted, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
