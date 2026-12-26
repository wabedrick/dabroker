// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'lodging.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

LodgingHost _$LodgingHostFromJson(Map<String, dynamic> json) => LodgingHost(
  id: (json['id'] as num).toInt(),
  name: json['name'] as String,
  isSuperhost: json['is_superhost'] as bool? ?? false,
);

Map<String, dynamic> _$LodgingHostToJson(LodgingHost instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'is_superhost': instance.isSuperhost,
    };

_Lodging _$LodgingFromJson(Map<String, dynamic> json) => _Lodging(
  id: _idFromJson(json['id']),
  hostId: (json['host_id'] as num?)?.toInt(),
  title: json['title'] as String,
  slug: json['slug'] as String?,
  type: json['type'] as String?,
  status: json['status'] as String?,
  isAvailable: json['is_available'] as bool?,
  isFavorited: json['is_favorited'] as bool? ?? false,
  stayQuote: json['stay_quote'] as Map<String, dynamic>?,
  pricePerNight: _doubleFromJson(json['price_per_night']),
  currency: json['currency'] as String?,
  maxGuests: _intFromJson(json['max_guests']),
  totalRooms: _intFromJson(json['total_rooms']),
  checkInTime: json['check_in_time'] as String?,
  description: json['description'] as String?,
  address: json['address'] as String?,
  city: json['city'] as String?,
  state: json['state'] as String?,
  country: json['country'] as String?,
  postalCode: json['postal_code'] as String?,
  latitude: _doubleFromJson(json['latitude']),
  longitude: _doubleFromJson(json['longitude']),
  amenities: (json['amenities'] as List<dynamic>?)
      ?.map((e) => e as String)
      .toList(),
  rules: _rulesFromJson(json['rules']),
  publishedAt: json['published_at'] == null
      ? null
      : DateTime.parse(json['published_at'] as String),
  approvedAt: json['approved_at'] == null
      ? null
      : DateTime.parse(json['approved_at'] as String),
  host: json['host'] == null
      ? null
      : LodgingHost.fromJson(json['host'] as Map<String, dynamic>),
  identityChecks: json['identity_checks'] == null
      ? null
      : ListingIdentityChecks.fromJson(
          json['identity_checks'] as Map<String, dynamic>,
        ),
  ownershipEvidenceReviewed:
      json['ownership_evidence_reviewed'] as bool? ?? false,
  media: _mediaFromJson(json['media']),
  rooms: (json['rooms'] as List<dynamic>?)
      ?.map((e) => LodgingRoom.fromJson(e as Map<String, dynamic>))
      .toList(),
  createdAt: json['created_at'] == null
      ? null
      : DateTime.parse(json['created_at'] as String),
  updatedAt: json['updated_at'] == null
      ? null
      : DateTime.parse(json['updated_at'] as String),
  distance: _doubleFromJson(json['distance']),
  averageRating: json['average_rating'] == null
      ? 0.0
      : _doubleFromJsonNonNull(json['average_rating']),
  ratingsCount: (json['ratings_count'] as num?)?.toInt() ?? 0,
);

Map<String, dynamic> _$LodgingToJson(_Lodging instance) => <String, dynamic>{
  'id': instance.id,
  'host_id': instance.hostId,
  'title': instance.title,
  'slug': instance.slug,
  'type': instance.type,
  'status': instance.status,
  'is_available': instance.isAvailable,
  'is_favorited': instance.isFavorited,
  'stay_quote': instance.stayQuote,
  'price_per_night': _doubleToJson(instance.pricePerNight),
  'currency': instance.currency,
  'max_guests': _intToJson(instance.maxGuests),
  'total_rooms': _intToJson(instance.totalRooms),
  'check_in_time': instance.checkInTime,
  'description': instance.description,
  'address': instance.address,
  'city': instance.city,
  'state': instance.state,
  'country': instance.country,
  'postal_code': instance.postalCode,
  'latitude': _doubleToJson(instance.latitude),
  'longitude': _doubleToJson(instance.longitude),
  'amenities': instance.amenities,
  'rules': instance.rules,
  'published_at': instance.publishedAt?.toIso8601String(),
  'approved_at': instance.approvedAt?.toIso8601String(),
  'host': instance.host?.toJson(),
  'identity_checks': instance.identityChecks?.toJson(),
  'ownership_evidence_reviewed': instance.ownershipEvidenceReviewed,
  'media': instance.media?.map((e) => e.toJson()).toList(),
  'rooms': instance.rooms?.map((e) => e.toJson()).toList(),
  'created_at': instance.createdAt?.toIso8601String(),
  'updated_at': instance.updatedAt?.toIso8601String(),
  'distance': _doubleToJson(instance.distance),
  'average_rating': instance.averageRating,
  'ratings_count': instance.ratingsCount,
};

_LodgingMedia _$LodgingMediaFromJson(Map<String, dynamic> json) =>
    _LodgingMedia(
      id: json['id'] as String?,
      url: json['url'] as String,
      thumbUrl: json['thumb_url'] as String?,
      previewUrl: json['preview_url'] as String?,
    );

Map<String, dynamic> _$LodgingMediaToJson(_LodgingMedia instance) =>
    <String, dynamic>{
      'id': instance.id,
      'url': instance.url,
      'thumb_url': instance.thumbUrl,
      'preview_url': instance.previewUrl,
    };
