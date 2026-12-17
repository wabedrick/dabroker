import 'package:broker_app/core/providers/room_list_controller.dart';
import 'package:broker_app/data/models/lodging_room.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'lodging_list_provider.dart';

/// A lodging's room types for its host. Saving goes through
/// `lodgingManagementProvider`, which also uploads room photos.
final lodgingRoomsProvider = StateNotifierProvider.autoDispose
    .family<
      RoomListController<LodgingRoom>,
      RoomListState<LodgingRoom>,
      String
    >((ref, lodgingId) {
      final repository = ref.watch(lodgingRepositoryProvider);
      final controller = RoomListController<LodgingRoom>(
        () => repository.fetchHostLodgingRooms(lodgingId),
        (room) => repository.deleteLodgingRoom(lodgingId, room.id),
      );
      controller.load();
      return controller;
    });
