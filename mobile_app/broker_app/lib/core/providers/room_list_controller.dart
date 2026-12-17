import 'package:flutter_riverpod/flutter_riverpod.dart';

class RoomListState<R> {
  const RoomListState({this.rooms = const [], this.loading = true, this.error});

  /// The last rooms received, kept on screen while a reload runs or fails.
  final List<R> rooms;
  final bool loading;

  /// Why the last load failed, if it did.
  final Object? error;
}

/// The rooms of one listing for its owner's room management page. Loads
/// with a generation guard so a slow, older reply cannot replace a newer
/// one, and reloads after each change. Property and lodging rooms share it;
/// the two functions are their repository load and delete calls.
class RoomListController<R> extends StateNotifier<RoomListState<R>> {
  RoomListController(this._load, this._remove) : super(RoomListState<R>());

  final Future<List<R>> Function() _load;
  final Future<void> Function(R room) _remove;
  int _generation = 0;

  Future<void> load() async {
    if (!mounted) return;
    final generation = ++_generation;
    state = RoomListState(rooms: state.rooms);
    try {
      final rooms = await _load();
      if (mounted && generation == _generation) {
        state = RoomListState(rooms: rooms, loading: false);
      }
    } catch (error) {
      if (mounted && generation == _generation) {
        state = RoomListState(rooms: state.rooms, loading: false, error: error);
      }
    }
  }

  /// Deletes [room], then reloads. A failed delete is rethrown for the page
  /// to report and leaves the list as it was.
  Future<void> remove(R room) async {
    state = RoomListState(rooms: state.rooms);
    try {
      await _remove(room);
    } catch (_) {
      if (mounted) state = RoomListState(rooms: state.rooms, loading: false);
      rethrow;
    }
    await load();
  }
}
