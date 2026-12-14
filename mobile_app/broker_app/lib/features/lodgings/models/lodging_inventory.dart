class LodgingInventory {
  const LodgingInventory({required this.availableRooms, required this.rooms});
  final int availableRooms;
  final Map<String, int> rooms;

  factory LodgingInventory.fromJson(Map<String, dynamic> json) {
    if (json['rooms'] != null && json['rooms'] is! List) {
      throw const FormatException(
        'Could not check room availability. Please try again.',
      );
    }
    int count(Object? value) {
      final number = value is num ? value : num.tryParse('$value');
      if (number == null ||
          !number.isFinite ||
          number < 0 ||
          number != number.round()) {
        throw const FormatException(
          'Could not check room availability. Please try again.',
        );
      }
      return number.toInt();
    }

    return LodgingInventory(
      availableRooms: count(json['available_rooms']),
      rooms: {
        for (final room
            in (json['rooms'] as List? ?? const []).whereType<Map>())
          if (room['id'] != null)
            room['id'].toString(): count(room['available_rooms']),
      },
    );
  }
}
