import 'package:freezed_annotation/freezed_annotation.dart';

part 'room.freezed.dart';
part 'room.g.dart';

@freezed
abstract class Room with _$Room {
  const factory Room({
    required String id,
    required String name,
    @JsonKey(fromJson: _roomPriceFromJson) required double price,
    required String currency,
    @Default([]) List<String> features,
    @JsonKey(name: 'is_available') @Default(true) bool isAvailable,
    String? description,
    @JsonKey(name: 'created_at') DateTime? createdAt,
    @JsonKey(name: 'updated_at') DateTime? updatedAt,
  }) = _Room;

  factory Room.fromJson(Map<String, dynamic> json) => _$RoomFromJson(json);
}

double _roomPriceFromJson(Object? value) {
  // Laravel's decimal cast serializes money as a string to preserve precision.
  final price = value is num
      ? value.toDouble()
      : value is String
      ? double.tryParse(value.trim())
      : null;
  if (price == null || !price.isFinite) {
    throw const FormatException('Room price must be a finite number.');
  }
  return price;
}
