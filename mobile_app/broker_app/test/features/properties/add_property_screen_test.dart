import 'package:broker_app/core/models/listing_photo_draft.dart';
import 'package:broker_app/core/widgets/listing_photo_editor.dart';
import 'dart:io';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/properties/providers/property_management_provider.dart';
import 'package:broker_app/features/properties/repositories/property_repository.dart';
import 'package:broker_app/features/properties/screens/add_property_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repository extends Mock implements PropertyRepository {}

class _Notifier extends PropertyManagementNotifier {
  _Notifier() : super(_Repository());
  Map<String, dynamic>? payload;
  @override
  Future<Property?> updateProperty(
    String id,
    Map<String, dynamic> data, {
    List<File>? newImages,
    List<String>? deletedImageIds,
    ListingPhotoDraft? photoDraft,
  }) async {
    payload = data;
    return null;
  }
}

Future<void> _open(
  WidgetTester tester,
  Property property,
  _Notifier notifier,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        photoOrderingProvider.overrideWith((ref) async => false),
        propertyManagementProvider.overrideWith((ref) => notifier),
      ],
      child: MaterialApp(home: AddPropertyScreen(property: property)),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _next(WidgetTester tester) async {
  await tester.tap(find.text('Next'));
  await tester.pumpAndSettle();
}

const house = Property(
  id: 'test',
  title: 'Demo House',
  type: 'house',
  category: 'sale',
  price: 100000,
  currency: 'UGX',
  size: 120,
  sizeUnit: 'sqm',
  city: 'Kampala',
  country: 'Uganda',
  metadata: {
    'bedrooms': 3,
    'bathrooms': 2,
    'tenure': 'mailo',
    'title_status': 'available',
  },
);

void main() {
  testWidgets(
    'switching house to land shows land fields and blocks missing details',
    (tester) async {
      final notifier = _Notifier();
      await _open(tester, house, notifier);
      await tester.tap(find.text('House'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Land').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('For Sale'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('For Rent').last);
      await tester.pumpAndSettle();
      await _next(tester);
      await _next(tester);
      expect(find.text('Land use *'), findsOneWidget);
      expect(find.text('Bedrooms *'), findsNothing);
      expect(find.text('Self-Contained'), findsNothing);
      expect(find.text('Separate Yaka Meter'), findsNothing);
      expect(find.text('Road Access'), findsOneWidget);
      await _next(tester);
      expect(find.text('Land use is required'), findsOneWidget);
      expect(notifier.payload, isNull);
    },
  );

  testWidgets('land rentals do not resubmit saved housing amenities', (
    tester,
  ) async {
    final notifier = _Notifier();
    await _open(
      tester,
      house.copyWith(
        type: 'land',
        size: 500,
        category: 'rent',
        amenities: [
          'Self-Contained',
          'Separate Yaka Meter',
          'Road Access',
          'Borehole',
        ],
        metadata: {
          'land_use': 'agricultural',
          'rent_period': 'monthly',
          'min_lease_months': 12,
        },
      ),
      notifier,
    );
    await _next(tester);
    await _next(tester);
    expect(find.text('Self-Contained'), findsNothing);
    expect(find.text('Separate Yaka Meter'), findsNothing);
    expect(find.text('Electricity Available'), findsOneWidget);
    await _next(tester);
    await _next(tester);
    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();
    expect(notifier.payload!['amenities'], ['Road Access', 'Borehole']);
  });

  testWidgets('rental uses monthly rent and UGX with optional building size', (
    tester,
  ) async {
    final notifier = _Notifier();
    await _open(
      tester,
      house.copyWith(
        category: 'rent',
        currency: null,
        size: null,
        metadata: {'bedrooms': 2, 'bathrooms': 1, 'min_lease_months': 6},
      ),
      notifier,
    );
    await _next(tester);
    await _next(tester);
    expect(find.text('Floor area (optional)'), findsOneWidget);
    expect(find.text('Rent payment period *'), findsNothing);
    await _next(tester);
    await _next(tester);
    expect(find.text('UGX'), findsOneWidget);
    expect(find.text('Rent per month (UGX) *'), findsOneWidget);
    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();
    expect(notifier.payload!['currency'], 'UGX');
    expect(notifier.payload!['size'], isNull);
    expect((notifier.payload!['metadata'] as Map)['rent_period'], 'monthly');
  });

  testWidgets('Uganda land shows the minimum and blocks undersized plots', (
    tester,
  ) async {
    final notifier = _Notifier();
    await _open(
      tester,
      house.copyWith(
        type: 'land',
        category: 'sale',
        size: 449.99,
        metadata: {
          'land_use': 'residential',
          'tenure': 'mailo',
          'title_status': 'available',
        },
      ),
      notifier,
    );
    await _next(tester);
    await _next(tester);
    expect(find.textContaining('Uganda land: minimum 450'), findsOneWidget);
    await _next(tester);
    expect(
      find.textContaining('Minimum 450 sqm for Uganda land'),
      findsOneWidget,
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Plot area *'),
      '450',
    );
    await _next(tester);
    expect(
      find.textContaining('Minimum 450 sqm for Uganda land'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('land still requires size', (tester) async {
    await _open(
      tester,
      house.copyWith(
        type: 'land',
        size: null,
        metadata: {
          'land_use': 'residential',
          'tenure': 'mailo',
          'title_status': 'available',
        },
      ),
      _Notifier(),
    );
    await _next(tester);
    await _next(tester);
    await _next(tester);
    expect(find.text('Plot area is required for land'), findsOneWidget);
  });

  testWidgets(
    'bank properties force sale and reveal asset and auction fields',
    (tester) async {
      final notifier = _Notifier();
      await _open(
        tester,
        house.copyWith(
          type: 'bank_property',
          category: 'sale',
          metadata: {
            'asset_type': 'land',
            'land_use': 'commercial',
            'tenure': 'mailo',
            'title_status': 'available',
            'bank_name': 'Demo bank',
            'bank_reference': 'Demo',
            'sale_method': 'auction',
            'auction_date': '2027-06-01',
          },
        ),
        notifier,
      );
      final category = tester.widget<DropdownButtonFormField<String>>(
        find.byKey(const ValueKey('category-bank_property-sale')),
      );
      expect(category.onChanged, isNull);
      final dropdown = tester.widget<DropdownButton<String>>(
        find.descendant(
          of: find.byKey(const ValueKey('category-bank_property-sale')),
          matching: find.byType(DropdownButton<String>),
        ),
      );
      expect(dropdown.items!.map((item) => item.value), ['sale']);
      expect(find.text('Property the bank is selling *'), findsOneWidget);
      expect(find.text('Land'), findsOneWidget);
      await _next(tester);
      await _next(tester);
      expect(find.text('Bank name *'), findsOneWidget);
      expect(find.text('Auction date *'), findsOneWidget);
      expect(find.text('Bedrooms *'), findsNothing);
    },
  );

  testWidgets('bank property cannot advance until its asset type is selected', (
    tester,
  ) async {
    await _open(tester, house.copyWith(type: 'bank_property'), _Notifier());
    await _next(tester);
    expect(
      find.text('Property the bank is selling is required'),
      findsOneWidget,
    );
    await tester.tap(find.text('Property the bank is selling *'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Land').last);
    await tester.pumpAndSettle();
    await _next(tester);
    await _next(tester);
    expect(find.text('Land use *'), findsOneWidget);
    expect(find.text('Bedrooms *'), findsNothing);
  });

  testWidgets(
    'submitting a rental sends lease terms and preserves custom metadata',
    (tester) async {
      final notifier = _Notifier();
      await _open(
        tester,
        house.copyWith(
          category: 'rent',
          metadata: {
            'bedrooms': 3,
            'bathrooms': 2,
            'rent_period': 'monthly',
            'min_lease_months': 6,
            'whatsapp': '+256700000000',
            'tenure': 'mailo',
          },
        ),
        notifier,
      );
      await _next(tester);
      await _next(tester);
      expect(find.text('Rent payment period *'), findsNothing);
      expect(find.text('Land tenure *'), findsNothing);
      await _next(tester);
      await _next(tester);
      await tester.tap(find.text('Update'));
      await tester.pumpAndSettle();
      final metadata = notifier.payload!['metadata'] as Map<String, dynamic>;
      expect(metadata['rent_period'], 'monthly');
      expect(metadata['min_lease_months'], 6);
      expect(metadata['whatsapp'], '+256700000000');
      expect(metadata.containsKey('tenure'), isFalse);
    },
  );
}
