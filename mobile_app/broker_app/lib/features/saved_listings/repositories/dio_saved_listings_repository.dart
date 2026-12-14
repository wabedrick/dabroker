import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:dio/dio.dart';

import '../models/saved_listing.dart';
import 'saved_listings_repository.dart';

class DioSavedListingsRepository implements SavedListingsRepository {
  DioSavedListingsRepository(this._dio);
  final Dio _dio;

  String _path(String kind) {
    if (kind != 'properties' && kind != 'lodgings') {
      throw ArgumentError.value(kind, 'kind', 'Unsupported saved listing kind');
    }
    return '/favorites/$kind';
  }

  @override
  Future<SavedListingsPage> fetchPage({
    required String kind,
    required int page,
  }) async {
    final response = await _dio.get<Object?>(
      _path(kind),
      queryParameters: {'page': page},
    );
    final payload = response.data;
    if (payload is! Map || payload['data'] is! List) {
      throw const FormatException('Invalid saved listings response');
    }
    final items = (payload['data'] as List)
        .map((raw) {
          if (raw is! Map) throw const FormatException('Invalid saved listing');
          final json = Map<String, dynamic>.from(raw);
          return kind == 'properties'
              ? SavedProperty(Property.fromJson(json))
              : SavedLodging(Lodging.fromJson(json));
        })
        .toList(growable: false);
    final meta = payload['meta'];
    if (meta != null && meta is! Map) {
      throw const FormatException('Invalid saved listing pagination');
    }
    final lastPage = meta is Map && meta['last_page'] != null
        ? int.tryParse(meta['last_page'].toString())
        : 1;
    if (lastPage == null || lastPage < 1) {
      throw const FormatException('Invalid saved listing pagination');
    }
    return SavedListingsPage(items: items, lastPage: lastPage);
  }

  @override
  Future<void> setSaved(SavedListingKey listing, {required bool saved}) async {
    final path = '${_path(listing.kind)}/${listing.id}';
    if (saved) {
      await _dio.post<void>(path);
    } else {
      await _dio.delete<void>(path);
    }
  }
}
