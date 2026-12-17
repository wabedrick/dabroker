import 'package:dio/dio.dart';

abstract interface class ListingReportRepository {
  /// Reports a property for moderator review.
  Future<void> report(String propertyId, String reason);
}

class DioListingReportRepository implements ListingReportRepository {
  DioListingReportRepository(this._dio);
  final Dio _dio;

  @override
  Future<void> report(String propertyId, String reason) async {
    await _dio.post<Object?>(
      '/properties/${Uri.encodeComponent(propertyId)}/reports',
      data: {'reason': reason},
    );
  }
}
