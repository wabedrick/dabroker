import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/lodging_room.dart';

import 'stay_price_estimate.dart';

/// A booking request being filled in: dates, room and guest counts, and the
/// availability last reported for those dates. Immutable; each change
/// returns a new draft with the counts kept within what the stay allows.
class LodgingBookingDraft {
  const LodgingBookingDraft._({
    required this.lodging,
    required this.room,
    required this.checkIn,
    required this.checkOut,
    required this.rooms,
    required this.guests,
    required this.available,
  });

  /// Starts with one guest and at least one room. [room] is null when
  /// booking the lodging rather than a specific room type.
  factory LodgingBookingDraft.start(
    Lodging lodging, {
    LodgingRoom? room,
    required DateTime checkIn,
    required DateTime checkOut,
    int rooms = 1,
  }) => LodgingBookingDraft._(
    lodging: lodging,
    room: room,
    checkIn: checkIn,
    checkOut: checkOut,
    rooms: rooms < 1 ? 1 : rooms,
    guests: 1,
    available: null,
  );

  final Lodging lodging;
  final LodgingRoom? room;
  final DateTime checkIn;
  final DateTime checkOut;
  final int rooms;
  final int guests;

  /// Rooms free for these dates, or null while unknown or after a failed
  /// check. Booking needs a known, positive figure.
  final int? available;

  int get nights => StayPriceEstimate.nightsBetween(checkIn, checkOut);
  double get rate => room?.price ?? lodging.pricePerNight ?? 0;
  String? get currency => room?.currency ?? lodging.currency;
  int get _capacityPerRoom => room?.capacity ?? lodging.maxGuests ?? 1;
  int get maxGuests => _capacityPerRoom * rooms;

  /// Never more than the free rooms (or the lodging's size while unknown),
  /// nor more than the room type has.
  int get maxRooms {
    final limit = available ?? lodging.totalRooms ?? 1;
    final quantity = room?.quantity ?? 1;
    return room == null || limit < quantity ? limit : quantity;
  }

  bool get fitsPriceLimit =>
      nights < 1 ||
      StayPriceEstimate(
        rate: rate,
        nights: nights,
        rooms: rooms,
      ).fitsBookingLimit;

  bool get soldOut => available != null && available! <= 0;
  bool get takesAllRooms =>
      available != null && available! > 0 && rooms >= available!;

  bool get canSubmit =>
      nights >= 1 &&
      fitsPriceLimit &&
      available != null &&
      available! > 0 &&
      rooms <= available!;

  bool get canAddRoom => rooms < maxRooms;
  bool get canRemoveRoom => rooms > 1;
  bool get canAddGuest => guests < maxGuests;
  bool get canRemoveGuest => guests > 1;

  LodgingBookingDraft _copy({
    DateTime? checkIn,
    DateTime? checkOut,
    int? rooms,
    int? guests,
    int? Function()? available,
  }) {
    final nextRooms = rooms ?? this.rooms;
    final nextGuests = guests ?? this.guests;
    final maxGuests = _capacityPerRoom * nextRooms;
    return LodgingBookingDraft._(
      lodging: lodging,
      room: room,
      checkIn: checkIn ?? this.checkIn,
      checkOut: checkOut ?? this.checkOut,
      rooms: nextRooms,
      guests: nextGuests > maxGuests ? maxGuests : nextGuests,
      available: available == null ? this.available : available(),
    );
  }

  /// New dates make the previous availability meaningless.
  LodgingBookingDraft withDates(DateTime checkIn, DateTime checkOut) =>
      _copy(checkIn: checkIn, checkOut: checkOut, available: () => null);

  /// Records the free rooms (null when the check failed) and lowers the
  /// room count to fit when it can.
  LodgingBookingDraft withAvailability(int? available) => _copy(
    rooms: available != null && available > 0 && rooms > available
        ? available
        : rooms,
    available: () => available,
  );

  LodgingBookingDraft addRoom() => canAddRoom ? _copy(rooms: rooms + 1) : this;
  LodgingBookingDraft removeRoom() =>
      canRemoveRoom ? _copy(rooms: rooms - 1) : this;
  LodgingBookingDraft addGuest() =>
      canAddGuest ? _copy(guests: guests + 1) : this;
  LodgingBookingDraft removeGuest() =>
      canRemoveGuest ? _copy(guests: guests - 1) : this;

  /// The body of the booking request.
  Map<String, dynamic> toRequest({String notes = ''}) => {
    'lodging_id': lodging.id,
    if (room != null) 'lodging_room_id': room!.id,
    'check_in': checkIn.toIso8601String(),
    'check_out': checkOut.toIso8601String(),
    'guests_count': guests,
    'rooms_count': rooms,
    'notes': notes,
  };
}
