import 'package:broker_app/data/models/property.dart';
import 'package:dio/dio.dart';

abstract interface class PromotedPropertyRepository {
  /// Sponsored properties for the current browse filters.
  Future<List<Property>> promoted(Map<String, dynamic> filters);
}

class DioPromotedPropertyRepository implements PromotedPropertyRepository {
  DioPromotedPropertyRepository(this._dio);
  final Dio _dio;

  @override
  Future<List<Property>> promoted(Map<String, dynamic> filters) async {
    // Homepage placements come first; featured placements fill an empty
    // homepage slot.
    for (final placement in const ['homepage', 'featured']) {
      final response = await _dio.get<Object?>(
        '/properties/promoted',
        queryParameters: {...filters, 'placement': placement},
      );
      final body = response.data;
      final items = body is Map ? body['data'] : null;
      if (items is! List) throw const FormatException('Invalid promotions');
      if (items.isNotEmpty) {
        return [
          for (final item in items)
            Property.fromJson(Map<String, dynamic>.from(item as Map)),
        ];
      }
    }
    return const [];
  }
}
