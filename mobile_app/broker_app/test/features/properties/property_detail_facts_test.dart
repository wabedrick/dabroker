import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/data/models/property_price_history.dart';
import 'package:broker_app/features/properties/models/property_detail_facts.dart';
import 'package:broker_app/features/properties/widgets/property_inquiry_sheets.dart';
import 'package:broker_app/features/properties/widgets/property_detail_sections.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (category, role) in [('sale', 'Seller'), ('rent', 'Host')]) {
    testWidgets('someone who joined as a buyer shows as $role on a $category', (
      tester,
    ) async {
      final property = Property(
        id: '1',
        title: 'Villa',
        category: category,
        owner: const PropertyUserSummary(
          id: 2,
          name: 'Listing owner',
          preferredRole: 'buyer',
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PropertyOwnerCard(
              owner: property.owner!,
              role: PropertyDetailFacts.of(property).ownerRole,
            ),
          ),
        ),
      );
      expect(find.text(role), findsOneWidget);
      expect(find.text('Buyer'), findsNothing);
    });
  }

  test('house facts come from metadata and are not repeated as details', () {
    final facts = PropertyDetailFacts.of(
      const Property(
        id: '1',
        title: 'Villa',
        type: 'house',
        category: 'sale',
        price: 250000,
        currency: 'USD',
        metadata: {
          'Bedrooms': 4,
          'bath-rooms': '3',
          'furnishing_level': 'Semi furnished',
          'HOA fee': 1200.5,
          'year_built': '2019-06-01',
          '_internal_note': 'hide me',
          'asset_type': 'land',
          'notes': 'null',
        },
      ),
    );

    expect(facts.keyFacts.facts, [
      (label: 'Beds', value: '4'),
      (label: 'Baths', value: '3'),
      (label: 'Furnishing', value: 'Semi furnished'),
      (label: 'Fees', value: '1,200.5'),
    ]);
    expect(facts.keyFacts.consumedKeys, {
      'bedrooms',
      'bath_rooms',
      'furnishing_level',
      'hoa_fee',
    });
    // Internal, empty and already-shown keys are dropped; dates are formatted.
    expect(facts.details, [(label: 'Year Built', value: 'Jun 1, 2019')]);
    expect(facts.category, 'For sale · House');
    expect(facts.price, 'USD 250,000');
  });

  test('land shows land facts and hides building metadata', () {
    final facts = PropertyDetailFacts.of(
      const Property(
        id: '2',
        title: 'Plot',
        type: 'bank_property',
        category: 'sale',
        houseAge: 10,
        size: 2,
        sizeUnit: 'acres',
        metadata: {
          'asset_type': 'land',
          'tenure': 'mailo_land',
          'bedrooms': 3,
          'soil': 'Loam',
        },
        amenities: ['Swimming Pool', 'fenced', 'Fenced', ' road access '],
      ),
    );

    expect(facts.isLand, isTrue);
    expect(facts.glance, [
      (label: 'Bank-owned asset', value: 'Land'),
      (label: 'Size', value: '2 acres'),
      (label: 'Tenure', value: 'Mailo Land'),
    ]);
    expect(facts.details, [(label: 'Soil', value: 'Loam')]);
    expect(facts.amenities, ['Fenced', 'Road Access']);
    expect(facts.category, 'For sale · Bank-owned property');
    expect(facts.price, 'Contact for price');
  });

  test('rent pricing, badges, owner status and auction eligibility', () {
    final property = Property(
      id: '3',
      title: 'Flat',
      type: 'apartment',
      category: 'rent',
      status: 'approved',
      price: 1000,
      currency: 'USD',
      size: 50,
      sizeUnit: 'sqm',
      verifiedAt: DateTime(2026),
      createdAt: DateTime(2026, 3, 4),
      metadata: const {'owner_identity_verified': true},
      priceHistory: [
        PropertyPriceHistory(
          oldPrice: 900,
          newPrice: 950,
          changedAt: DateTime(2026, 1),
        ),
        PropertyPriceHistory(
          oldPrice: 1100,
          newPrice: 1000,
          changedAt: DateTime(2026, 2),
        ),
      ],
    );
    final facts = PropertyDetailFacts.of(property, isOwner: true);

    expect(facts.price, 'USD 1,000 / month');
    expect(facts.priceCaption, 'Monthly rent');
    expect(facts.badges, ['Verified owner', 'Ownership evidence reviewed']);
    expect(facts.pricing, [
      (label: 'Monthly rent per sqm', value: 'USD 20.00'),
      (label: 'Last price change', value: '−USD 100'),
      (label: 'Listed on', value: 'Mar 4, 2026'),
    ]);
    expect(
      facts.glance,
      contains((label: 'Publication status', value: 'Approved')),
    );
    expect(facts.canScheduleAuction, isTrue);
    expect(
      PropertyDetailFacts.of(
        property.copyWith(isAvailable: false),
      ).canScheduleAuction,
      isFalse,
    );
    expect(
      PropertyDetailFacts.of(property).glance.map((f) => f.label),
      isNot(contains('Publication status')),
    );
  });

  test('location and relative time', () {
    PropertyDetailFacts facts(String? city, String? state) =>
        PropertyDetailFacts.of(
          Property(id: '4', title: 'T', city: city, state: state),
        );
    expect(facts(null, null).location, isNull);
    expect(facts('Kampala', 'Central').location, 'Kampala, Central');
    expect(facts(null, 'Central').location, 'Central');

    final now = DateTime(2026, 12, 18, 12);
    expect(formatTimeAgo(now, now: now), 'just now');
    expect(
      formatTimeAgo(now.subtract(const Duration(hours: 3)), now: now),
      '3h ago',
    );
    expect(
      formatTimeAgo(now.subtract(const Duration(days: 65)), now: now),
      '2mo ago',
    );
    expect(
      formatTimeAgo(now.subtract(const Duration(days: 800)), now: now),
      '2y ago',
    );
  });

  test('viewing request message keeps the layout owners read', () {
    expect(
      viewingRequestMessage(
        title: 'Villa',
        date: 'Monday, Dec 21, 2026',
        slot: 'Morning (09:00 AM - 12:00 PM)',
        note: '  Bring the title  ',
      ),
      '📅 [SITE VISIT REQUEST]\nProperty: Villa\nDate: Monday, Dec 21, 2026\n'
      'Time: Morning (09:00 AM - 12:00 PM)\nNote: Bring the title\n'
      'Status: Pending Confirmation',
    );
    expect(
      viewingRequestMessage(title: 'Villa', date: 'D', slot: 'S'),
      isNot(contains('Note:')),
    );
  });
}
