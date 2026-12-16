import 'package:dio/dio.dart';
import '../../../core/utils/api_error_handler.dart';
import '../models/owner_statistics.dart';
import '../models/subscription.dart';
import 'owner_statistics_repository.dart';

class DioOwnerStatisticsRepository implements OwnerStatisticsRepository {
  DioOwnerStatisticsRepository(this._dio);
  final Dio _dio;

  @override
  Future<OwnerStatisticsPage> fetch(
    SubscriptionScope scope, {
    required int days,
    required int page,
  }) async {
    try {
      final response = await _dio.get<Object?>(
        '/owner/statistics',
        queryParameters: {
          'country': scope.country,
          'days': days,
          'page': page,
          if (scope.organization != null) 'organization': scope.organization,
        },
      );
      final body = _map(response.data);
      final data = body['data'];
      if (data is! List) throw const FormatException();
      final current = _count(body['current_page'] ?? page),
          last = _count(body['last_page']);
      if (current < 1 || last < 1) throw const FormatException();
      return OwnerStatisticsPage(
        page: current,
        lastPage: last,
        items: data.map((value) {
          final item = _map(value);
          return OwnerListingStatistics(
            id: _text(item['id']),
            title: _text(item['title']),
            status: _text(item['status']),
            enquiries: _count(item['enquiries']),
            saves: _count(item['saves']),
          );
        }),
      );
    } on DioException catch (error) {
      throw OwnerStatisticsFailure(
        ApiErrorHandler.getErrorMessage(error),
        statusCode: error.response?.statusCode,
      );
    } on FormatException {
      throw const OwnerStatisticsFailure(
        'Could not read listing statistics. Please refresh and try again.',
      );
    }
  }

  static Map _map(Object? value) {
    if (value is Map) return value;
    throw const FormatException();
  }

  static String _text(Object? value) {
    if (value is String && value.trim().isNotEmpty) return value;
    throw const FormatException();
  }

  static int _count(Object? value) {
    final number = switch (value) {
      int n => n,
      String n => int.tryParse(n),
      _ => null,
    };
    if (number != null && number >= 0) return number;
    throw const FormatException();
  }
}
