import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/lodgings/models/lodging_listing_draft.dart';
import 'package:broker_app/features/properties/models/property_listing_draft.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('property draft', () {
    const valid = PropertyListingDraft(
      type: 'house',
      category: 'rent',
      title: ' Garden house ',
      price: '1.5M',
      city: 'Kampala',
      country: 'Uganda',
      latitude: '0.31',
      longitude: '32.58',
      houseAge: '12',
      amenities: ['Parking', 'Fenced'],
      details: {'bedrooms': '3', 'bathrooms': '2', 'min_lease_months': '12'},
    );

    test('a complete rental is valid and goes on to room setup', () {
      expect(valid.invalidStep(), isNull);
      expect(valid.needsRooms, isTrue);
      expect(valid.priceLabel, 'Rent per month (UGX) *');
      final payload = valid.toPayload(organizationId: 'org-1');
      expect(payload['title'], 'Garden house');
      expect(payload['price'], 1500000);
      expect(payload['organization'], 'org-1');
      expect(payload['house_age'], 12);
      expect((payload['metadata'] as Map)['rent_period'], 'monthly');
      expect(valid.toPayload().containsKey('organization'), isFalse);
    });

    test('points at the first step that needs attention', () {
      PropertyListingDraft change({
        String type = 'house',
        String city = 'Kampala',
        String latitude = '0.31',
        String houseAge = '12',
        String price = '1.5M',
        Map<String, String>? details,
      }) => PropertyListingDraft(
        type: type,
        category: 'rent',
        title: 'T',
        price: price,
        city: city,
        country: 'Uganda',
        latitude: latitude,
        longitude: '32.58',
        houseAge: houseAge,
        details: details ?? valid.details,
      );

      expect(change(type: 'bank_property').invalidStep(), 0);
      expect(change(city: ' ').invalidStep(), 1);
      // A latitude without a longitude, or out of range, is a location error.
      expect(change(latitude: '95').invalidStep(), 1);
      expect(change(houseAge: '201').invalidStep(), 2);
      expect(change(details: {'bedrooms': '3'}).invalidStep(), 2);
      expect(change(price: '0').invalidStep(), 4);
    });

    test('land needs a plot area and is not let by the room', () {
      const land = PropertyListingDraft(
        type: 'land',
        title: 'Plot',
        price: '20M',
        city: 'Mukono',
        country: 'Uganda',
        houseAge: '5',
        details: {
          'land_use': 'residential',
          'tenure': 'freehold',
          'title_status': 'available',
        },
      );
      expect(land.invalidStep(), 2);
      final sized = PropertyListingDraft(
        type: land.type,
        title: land.title,
        price: land.price,
        city: land.city,
        country: land.country,
        size: '0.5',
        sizeUnit: 'acres',
        houseAge: land.houseAge,
        details: land.details,
      );
      expect(sized.invalidStep(), isNull);
      expect(sized.needsRooms, isFalse);
      expect(sized.toPayload()['house_age'], isNull);
      expect(sized.toPayload()['available_from'], isNull);
    });

    test('editing starts from the listing', () {
      final draft = PropertyListingDraft.from(
        const Property(
          id: 'p',
          title: 'Old',
          type: 'bank_property',
          category: 'rent',
          price: 900,
          metadata: {'rent_period': 'weekly', 'bedrooms': 2},
        ),
      );
      // Bank-owned listings are only sold.
      expect(draft.category, 'sale');
      // It was stored as a weekly rent, so the amount is asked for again.
      expect(draft.price, '');
      expect(draft.details['bedrooms'], '2');

      final rental = PropertyListingDraft.from(
        const Property(
          id: 'r',
          title: 'Weekly',
          type: 'house',
          category: 'rent',
          price: 50,
          metadata: {'rent_period': 'weekly'},
        ),
      );
      // A weekly rent is asked for again as a monthly amount.
      expect(rental.price, '');
      expect(PropertyListingDraft.categoryFor('rental', 'sale'), 'rent');
    });
  });

  group('lodging draft', () {
    const valid = LodgingListingDraft(
      type: 'lodge',
      title: 'Lake lodge',
      price: '0',
      description: 'Quiet',
      city: 'Jinja',
      country: 'Uganda',
      maxGuests: '2',
      totalRooms: '6',
    );

    test('validates each step', () {
      expect(valid.invalidStep(), isNull);
      expect(const LodgingListingDraft(type: '').invalidStep(), 0);
      expect(
        LodgingListingDraft(
          type: 'lodge',
          city: 'Jinja',
          country: 'Uganda',
          description: 'Quiet',
          maxGuests: '0',
        ).invalidStep(),
        2,
      );
      expect(
        LodgingListingDraft(
          type: 'lodge',
          title: 'x' * 256,
          price: '10',
          description: 'Quiet',
          city: 'Jinja',
          country: 'Uganda',
          maxGuests: '2',
        ).invalidStep(),
        4,
      );
      expect(LodgingListingDraft.priceError('-1'), isNotNull);
      expect(LodgingListingDraft.priceError('0'), isNull);
    });

    test('payload and editing', () {
      final payload = valid.toPayload(amenities: ['Wifi']);
      expect(payload['price_per_night'], 0);
      expect(payload['total_rooms'], 6);
      expect(payload['check_in_time'], '14:00');
      expect(
        LodgingListingDraft.from(
          const Lodging(id: 'c', title: 'C', checkInTime: '18:30'),
        ).toPayload()['check_in_time'],
        '18:30',
      );
      expect(payload['amenities'], ['Wifi']);
      expect(payload.containsKey('organization'), isFalse);

      expect(
        LodgingListingDraft.from(
          const Lodging(id: 'a', title: 'A', type: 'apartments'),
        ).type,
        '',
      );
      final guesthouse = LodgingListingDraft.from(
        const Lodging(id: 'g', title: 'G', type: 'guesthouse'),
      );
      expect((guesthouse.type, guesthouse.totalRooms), ('guest_house', '1'));
    });
  });
}
