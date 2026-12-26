import 'dart:convert';

import 'package:broker_app/core/storage/offline_vault.dart';
import 'package:broker_app/data/models/booking.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/lodging_room.dart';

/// A booking as it was when this phone last received it from the server.
class SavedBooking {
  const SavedBooking(this.booking, this.savedAt);
  final Booking booking;
  final DateTime savedAt;
}

/// One account's own trips, kept on the phone to be read without a connection.
///
/// Reservations made by other people are never saved: they hold guests' names
/// and email addresses. Saved copies are for display only. Decisions always
/// fetch the current booking.
class SavedBookings {
  SavedBookings(
    this.accountId, {
    OfflineVault vault = const OfflineVault(),
    DateTime Function() now = DateTime.now,
  }) : _vault = vault,
       _now = now;

  /// The platform's secure storage is meant for small values.
  static const maxSaved = 20;

  /// As long as a sign-in lasts on the server without being ended early.
  static const maxAge = Duration(days: 30);

  final int accountId;
  final OfflineVault _vault;
  final DateTime Function() _now;

  /// Newest booking first, like the server's list.
  Future<List<SavedBooking>> all() async =>
      _decode(await _vault.read(OfflineVault.bookingsKey));

  Future<SavedBooking?> find(String publicId) async {
    for (final saved in await all()) {
      if (saved.booking.publicId == publicId) return saved;
    }
    return null;
  }

  /// Adds or updates [bookings]. With [complete] they are all the account has,
  /// so every other saved copy is dropped.
  Future<void> save(Iterable<Booking> bookings, {bool complete = false}) {
    final own = bookings.where((b) => b.userId == accountId).toList();
    if (own.isEmpty && !complete) return Future.value();
    final savedAt = _now();
    return _change((current) {
      final merged = {
        if (!complete)
          for (final saved in current) saved.booking.publicId: saved,
        for (final booking in own)
          booking.publicId: SavedBooking(_essentials(booking), savedAt),
      };
      return _mostUseful(merged.values);
    });
  }

  Future<void> remove(String publicId) => _change(
    (current) => current.where((s) => s.booking.publicId != publicId),
  );

  Future<void> _change(
    Iterable<SavedBooking> Function(List<SavedBooking> current) change,
  ) => _vault.update(
    OfflineVault.bookingsKey,
    (current) => jsonEncode({
      'account': accountId,
      'items': [
        for (final saved in change(_decode(current)))
          {
            'saved_at': saved.savedAt.toUtc().toIso8601String(),
            'booking': saved.booking.toJson(),
          },
      ],
    }),
  );

  /// Unreadable data and another account's data both count as nothing saved.
  List<SavedBooking> _decode(String? value) {
    if (value == null) return const [];
    try {
      final data = jsonDecode(value) as Map<String, dynamic>;
      if (data['account'] != accountId) return const [];
      final oldest = _now().subtract(maxAge);
      return [
        for (final item in data['items'] as List)
          if (DateTime.parse(item['saved_at'] as String) case final savedAt
              when savedAt.isAfter(oldest))
            SavedBooking(
              Booking.fromJson(item['booking'] as Map<String, dynamic>),
              savedAt,
            ),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Current and future stays are kept ahead of past and cancelled ones.
  List<SavedBooking> _mostUseful(Iterable<SavedBooking> saved) {
    final now = _now();
    final today = DateTime(now.year, now.month, now.day);
    bool upcoming(SavedBooking s) =>
        s.booking.status != 'cancelled' && !s.booking.checkOut.isBefore(today);
    int newestFirst(SavedBooking a, SavedBooking b) =>
        (b.booking.createdAt ?? DateTime(0)).compareTo(
          a.booking.createdAt ?? DateTime(0),
        );
    final sorted = saved.toList()..sort(newestFirst);
    return [
      ...sorted.where(upcoming),
      ...sorted.where((s) => !upcoming(s)),
    ].take(maxSaved).toList()..sort(newestFirst);
  }

  /// Only what the booking screens show, without photos, descriptions or the
  /// account's own contact details.
  Booking _essentials(Booking booking) {
    final lodging = booking.lodging, room = booking.lodgingRoom;
    return booking.copyWith(
      user: null,
      availableRooms: null,
      lodging: lodging == null
          ? null
          : Lodging(
              id: lodging.id,
              hostId: lodging.hostId,
              title: lodging.title,
              currency: lodging.currency,
              address: lodging.address,
              host: lodging.host,
            ),
      lodgingRoom: room == null
          ? null
          : LodgingRoom(id: room.id, name: room.name),
    );
  }
}
