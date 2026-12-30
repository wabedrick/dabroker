import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/data/models/room.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/properties/screens/property_detail_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Client extends Mock implements DioClient {}

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth()
    : super(
        AuthState(
          user: User(
            id: 7,
            name: 'Demo super admin',
            preferredRole: 'super_admin',
            status: 'active',
            roles: ['super_admin'],
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026),
          ),
          isAuthenticated: true,
        ),
      );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> roomJson(Object? price) => {
  'id': 'room-1',
  'name': 'Garden room',
  'price': price,
  'currency': 'UGX',
  'features': ['Parking'],
  'is_available': true,
};
Map<String, dynamic> propertyJson() => {
  'id': 'pending-property',
  'title': 'Pending Kampala house',
  'type': 'house',
  'category': 'rent',
  'status': 'pending',
  'price': '500000.00',
  'size': '100.50',
  'latitude': '0.3476000',
  'longitude': '32.5825000',
  'currency': 'UGX',
  'city': 'Kampala',
  'country': 'Uganda',
  'is_available': true,
  'owner': {
    'id': 7,
    'name': 'Demo super admin',
    'preferred_role': 'super_admin',
  },
  'rooms': [roomJson('125000.50')],
  'gallery': [],
  'price_history': [
    {
      'id': 1,
      'old_price': '450000.00',
      'new_price': '500000.00',
      'changed_at': '2026-12-11T08:00:00Z',
    },
  ],
};

void main() {
  test('property detail accepts Laravel decimal strings in nested rooms', () {
    final property = Property.fromJson(propertyJson());
    expect(property.status, 'pending');
    expect(property.price, 500000);
    expect(property.rooms!.single.price, 125000.50);
    expect(property.rooms!.single.toJson()['price'], 125000.50);
    expect(property.priceHistory!.single.newPrice, 500000);
  });
  test('room prices also accept JSON integers, fractions and zero', () {
    for (final price in [125000, 125000.50, 0, '0.00']) {
      expect(
        Room.fromJson(roomJson(price)).price,
        double.parse(price.toString()),
      );
    }
  });
  test(
    'invalid or missing room prices cannot silently turn into free rooms',
    () {
      for (final price in [null, '', 'not a price', 'NaN', 'Infinity', true]) {
        expect(() => Room.fromJson(roomJson(price)), throwsFormatException);
      }
    },
  );
  testWidgets(
    'super admin can open a pending property with decimal-string rooms',
    (tester) async {
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'));
      final requests = <RequestOptions>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requests.add(options);
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {'data': propertyJson()},
              ),
            );
          },
        ),
      );
      final client = _Client();
      when(() => client.dio).thenReturn(dio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioClientProvider.overrideWithValue(client),
            authStateProvider.overrideWith((ref) => _Auth()),
          ],
          child: const MaterialApp(
            home: PropertyDetailScreen(propertyId: 'pending-property'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        requests.map((request) => request.path).where((p) => p != '/features'),
        ['/properties/pending-property'],
      );
      expect(find.text('Pending Kampala house'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
