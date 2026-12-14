import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/features/lodgings/screens/host_lodging_room_list_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Client implements DioClient {
  @override
  final dio = Dio(BaseOptions(baseUrl: 'https://example.invalid'));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('room inventory builds nearby thumbnails with bounded decoding', (
    tester,
  ) async {
    final client = _Client();
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          handler.resolve(
            Response(
              requestOptions: request,
              statusCode: 200,
              data: {
                'data': List.generate(
                  60,
                  (i) => {
                    'id': '$i',
                    'name': 'Room $i',
                    'price': 150000,
                    'currency': 'UGX',
                    'media': [
                      {
                        'id': '$i',
                        'url': 'https://example.invalid/room-$i.jpg',
                      },
                    ],
                  },
                ),
              },
            ),
          );
        },
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [dioClientProvider.overrideWithValue(client)],
        child: const MaterialApp(
          home: HostLodgingRoomListScreen(
            lodging: Lodging(
              id: 'stay',
              title: 'Garden lodge',
              currency: 'UGX',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final images = tester.widgetList<Image>(find.byType(Image)).toList();
    expect(images, isNotEmpty);
    expect(images.length, lessThan(10));
    for (final image in images) {
      expect(image.image, isA<ResizeImage>());
      expect((image.image as ResizeImage).width, inInclusiveRange(128, 1600));
    }
    expect(tester.takeException(), isNull);
  });
  for (final currency in ['UGX', 'USD']) {
    testWidgets('editing preserves the room currency $currency', (
      tester,
    ) async {
      final client = _Client();
      Map<String, dynamic>? saved;
      final room = <String, dynamic>{
        'id': 'room',
        'name': 'Garden suite',
        'price': 150000,
        'currency': currency,
        'quantity': 2,
        'capacity': 3,
      };
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            if (request.method == 'PUT') {
              saved = Map<String, dynamic>.from(request.data as Map);
            }
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: {
                  'data': request.method == 'GET'
                      ? [room]
                      : {...room, ...?saved},
                },
              ),
            );
          },
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [dioClientProvider.overrideWithValue(client)],
          child: const MaterialApp(
            home: HostLodgingRoomListScreen(
              lodging: Lodging(
                id: 'stay',
                title: 'Garden lodge',
                currency: 'UGX',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.edit));
      await tester.pumpAndSettle();
      final price = find.widgetWithText(TextFormField, 'Price per night');
      await tester.enterText(price, '175000');
      final save = find.widgetWithText(ElevatedButton, 'Save Changes');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(saved?['currency'], currency);
      expect(saved?['price'], 175000);
      expect(tester.takeException(), isNull);
    });
  }
}
