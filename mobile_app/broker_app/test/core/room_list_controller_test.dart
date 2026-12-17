import 'dart:async';

import 'package:broker_app/core/providers/room_list_controller.dart';
import 'package:broker_app/features/properties/providers/property_rooms_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a slower, older load cannot replace a newer one', () async {
    final replies = [Completer<List<String>>(), Completer<List<String>>()];
    var call = 0;
    final controller = RoomListController<String>(
      () => replies[call++].future,
      (_) async {},
    );

    final older = controller.load();
    final newer = controller.load();
    replies[1].complete(['new']);
    await newer;
    replies[0].complete(['old']);
    await older;

    expect(controller.state.rooms, ['new']);
    expect(controller.state.loading, isFalse);
  });

  test('a failed load keeps the rooms already shown', () async {
    var fail = false;
    final controller = RoomListController<String>(() async {
      if (fail) throw StateError('offline');
      return ['a'];
    }, (_) async {});

    await controller.load();
    fail = true;
    await controller.load();

    expect(controller.state.rooms, ['a']);
    expect(controller.state.error, isA<StateError>());
  });

  test('delete reloads, and a failed delete is rethrown', () async {
    final rooms = ['a', 'b'];
    final controller = RoomListController<String>(() async => [...rooms], (
      room,
    ) async {
      if (room == 'locked') throw StateError('in use');
      rooms.remove(room);
    });
    await controller.load();

    await controller.remove('a');
    expect(controller.state.rooms, ['b']);

    await expectLater(controller.remove('locked'), throwsStateError);
    expect(controller.state.rooms, ['b']);
    expect(controller.state.loading, isFalse);
  });

  test('property room features are typed as a comma-separated list', () {
    expect(
      PropertyRoomsController.payload(
        name: 'Room 1',
        price: 300,
        currency: 'USD',
        description: '',
        features: ' WiFi, , Balcony ,',
        available: false,
      ),
      {
        'name': 'Room 1',
        'price': 300,
        'currency': 'USD',
        'description': '',
        'features': ['WiFi', 'Balcony'],
        'is_available': false,
      },
    );
  });
}
