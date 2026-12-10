import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/lodging_list_response.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const listing = <String, dynamic>{
    'id': 'demo-hotel',
    'title': 'DEMO: Kampala City Hotel',
  };

  test('parses legacy flags and ignores disabled rules', () {
    final lodging = Lodging.fromJson({
      ...listing,
      'rules': {'no_smoking': true, 'no_pets': false},
    });
    expect(lodging.rules, ['No smoking']);
    expect(lodging.toJson()['rules'], ['No smoking']);
  });

  test('preserves canonical lists and custom rule text', () {
    expect(
      Lodging.fromJson({
        ...listing,
        'rules': ['No smoking', 'Check in after 14:00'],
      }).rules,
      ['No smoking', 'Check in after 14:00'],
    );
    expect(
      Lodging.fromJson({
        ...listing,
        'rules': {'arrival': ' Check in after 14:00 '},
      }).rules,
      ['Check in after 14:00'],
    );
  });

  test('handles absent, null, empty, and disabled rules', () {
    expect(Lodging.fromJson(listing).rules, isNull);
    expect(Lodging.fromJson({...listing, 'rules': null}).rules, isNull);
    expect(Lodging.fromJson({...listing, 'rules': <String>[]}).rules, isEmpty);
    expect(
      Lodging.fromJson({...listing, 'rules': <String, dynamic>{}}).rules,
      isEmpty,
    );
    expect(
      Lodging.fromJson({
        ...listing,
        'rules': {'no_smoking': false},
      }).rules,
      isEmpty,
    );
  });

  test('loads a paginated seeded response including room and photo data', () {
    final response = LodgingListResponse.fromJson({
      'data': [
        {
          ...listing,
          'status': 'approved',
          'is_available': true,
          'price_per_night': '180000.00',
          'currency': 'UGX',
          'total_rooms': 5,
          'max_guests': 2,
          'rules': {'no_smoking': true},
          'amenities': ['wifi', 'parking', 'breakfast'],
          'host': {
            'id': 1,
            'name': 'DaBroker Demo Stays',
            'is_superhost': false,
          },
          'media': [
            {'id': 'photo-1', 'url': 'https://example.com/demo-hotel.jpg'},
          ],
          'rooms': [
            {
              'id': 'demo-room',
              'name': 'DEMO: Standard Double Room',
              'price': 180000,
              'currency': 'UGX',
              'capacity': 2,
              'quantity': 5,
              'features': ['wifi', 'parking'],
              'media': [
                {'id': 'photo-2', 'url': 'https://example.com/demo-room.jpg'},
              ],
            },
          ],
        },
      ],
      'meta': {'current_page': 1, 'last_page': 1, 'per_page': 15, 'total': 1},
    });
    final lodging = response.data.single;
    expect(lodging.rules, ['No smoking']);
    expect(lodging.pricePerNight, 180000);
    expect(lodging.rooms!.single.quantity, 5);
    expect(lodging.rooms!.single.features, ['wifi', 'parking']);
    expect(lodging.media!.single.url, 'https://example.com/demo-hotel.jpg');
    expect(
      lodging.rooms!.single.media!.single.url,
      'https://example.com/demo-room.jpg',
    );
    expect(Lodging.fromJson(lodging.toJson()).rules, ['No smoking']);
  });

  test('rejects an unrelated scalar rules value with a clear format error', () {
    expect(
      () => Lodging.fromJson({...listing, 'rules': 42}),
      throwsFormatException,
    );
  });
}
