import 'package:broker_app/core/providers/room_list_controller.dart';
import 'package:broker_app/data/models/room.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../repositories/property_repository.dart';
import 'property_list_provider.dart';

/// A property's rooms for its owner, with the add, edit and delete commands.
class PropertyRoomsController extends RoomListController<Room> {
  PropertyRoomsController(this.propertyId, PropertyRepository repository)
    : _repository = repository,
      super(
        () => repository.getRooms(propertyId),
        (room) => repository.deleteRoom(propertyId, room.id),
      );

  final String propertyId;
  final PropertyRepository _repository;

  /// Creates a room, or updates [room], then reloads the list. Failures are
  /// rethrown for the dialog to report.
  Future<void> save(Room? room, Map<String, dynamic> data) async {
    if (room == null) {
      await _repository.createRoom(propertyId, data);
    } else {
      await _repository.updateRoom(propertyId, room.id, data);
    }
    await load();
  }

  /// The request body for the room dialog. Features are typed as a
  /// comma-separated list.
  static Map<String, dynamic> payload({
    required String name,
    required double price,
    required String? currency,
    required String description,
    required String features,
    required bool available,
  }) => {
    'name': name,
    'price': price,
    'currency': currency,
    'description': description,
    'features': [
      for (final feature in features.split(','))
        if (feature.trim().isNotEmpty) feature.trim(),
    ],
    'is_available': available,
  };
}

final propertyRoomsProvider = StateNotifierProvider.autoDispose
    .family<PropertyRoomsController, RoomListState<Room>, String>((
      ref,
      propertyId,
    ) {
      final controller = PropertyRoomsController(
        propertyId,
        ref.watch(propertyRepositoryProvider),
      );
      controller.load();
      return controller;
    });
