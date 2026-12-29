import 'package:broker_app/core/api/api_endpoints.dart';
import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/data/models/lodging.dart';

import 'package:broker_app/features/admin/models/admin_analytics.dart';
import 'package:broker_app/features/admin/models/admin_dashboard_stats.dart';
import 'package:broker_app/features/admin/models/content_report.dart';
import 'package:broker_app/features/admin/models/moderation_failure.dart';
import 'package:broker_app/features/admin/models/moderation_log.dart';
import 'package:broker_app/core/utils/api_error_handler.dart';
import 'package:broker_app/features/admin/models/user_list_response.dart';
import 'package:broker_app/data/models/property_list_response.dart';
import 'package:broker_app/data/models/lodging_list_response.dart';

class AdminRepository {
  AdminRepository(this._dioClient);

  final DioClient _dioClient;

  Future<AdminDashboardStats> fetchDashboardStats() async {
    final response = await _dioClient.dio.get(ApiEndpoints.adminDashboardStats);
    return AdminDashboardStats.fromJson(response.data as Map<String, dynamic>);
  }

  Future<AdminAnalytics> fetchDashboardAnalytics({int rangeDays = 30}) async {
    final response = await _dioClient.dio.get(
      ApiEndpoints.adminDashboardAnalytics,
      queryParameters: {'range_days': rangeDays},
    );
    return AdminAnalytics.fromJson(response.data as Map<String, dynamic>);
  }

  Future<ModerationLogResponse> fetchModerationLogs({
    int page = 1,
    int perPage = 20,
    String? entityType,
    String? action,
    DateTime? dateFrom,
    DateTime? dateTo,
  }) async {
    final response = await _dioClient.dio.get(
      ApiEndpoints.adminModerationLogs,
      queryParameters: {
        'page': page,
        'per_page': perPage,
        if (entityType != null) 'entity_type': entityType,
        if (action != null) 'action': action,
        if (dateFrom != null) 'date_from': dateFrom.toIso8601String(),
        if (dateTo != null) 'date_to': dateTo.toIso8601String(),
      },
    );
    return ModerationLogResponse.fromJson(
      response.data as Map<String, dynamic>,
    );
  }

  /// Reported content, or only [reportId] when it is set.
  Future<({List<ContentReport> reports, bool hasMore})> fetchContentReports({
    bool closed = false,
    int page = 1,
    String? reportId,
  }) async {
    final response = await _dioClient.dio.get<Map<String, dynamic>>(
      '/admin/moderation/reports',
      queryParameters: {
        'view': closed ? 'closed' : 'open',
        'page': page,
        'report': ?reportId,
      },
      options: CacheOptions(
        store: null,
        policy: CachePolicy.noCache,
      ).toOptions(),
    );
    final body = response.data!;
    return (
      reports: [
        for (final item in body['data'] as List)
          ContentReport.fromJson(item as Map<String, dynamic>),
      ],
      hasMore: (body['current_page'] as num) < (body['last_page'] as num),
    );
  }

  Future<void> reviewContentReport(
    String reportId,
    ReportDecision decision,
    String resolution,
  ) => _dioClient.dio.patch<Object?>(
    '/admin/moderation/reports/$reportId',
    data: {
      'status': decision.status,
      'action': decision.action,
      if (resolution.isNotEmpty) 'resolution': resolution,
    },
  );

  Future<UserListResponse> fetchUsers({
    int page = 1,
    String? search,
    String? role,
  }) async {
    final response = await _dioClient.dio.get(
      ApiEndpoints.adminUsers,
      queryParameters: {
        'page': page,
        if (search != null && search.isNotEmpty) 'search': search,
        if (role != null && role != 'all') 'role': role,
      },
    );
    return UserListResponse.fromJson(response.data as Map<String, dynamic>);
  }

  Future<User> updateUser(String id, Map<String, dynamic> data) async {
    final response = await _dioClient.dio.patch(
      ApiEndpoints.adminUser(id),
      data: data,
    );
    return User.fromJson(response.data['data'] as Map<String, dynamic>);
  }

  Future<void> promoteAdmin(int id) async {
    await _dioClient.dio.post('/admin/users/$id/promote');
  }

  Future<void> requestDeletion(String kind, String key, String reason) async {
    await _dioClient.dio.post(
      '/admin/deletion-requests',
      data: {'target_type': kind, 'target_key': key, 'reason': reason},
    );
  }

  Future<PropertyListResponse> fetchProperties({
    int page = 1,
    String? status,
  }) async {
    final response = await _dioClient.dio.get(
      ApiEndpoints.adminProperties,
      queryParameters: {'page': page, if (status != null) 'status': status},
    );
    return PropertyListResponse.fromJson(response.data as Map<String, dynamic>);
  }

  Future<Property> approveProperty(String id) => _moderate(() async {
    final response = await _dioClient.dio.post(
      ApiEndpoints.adminPropertyApprove(id),
    );
    return Property.fromJson(response.data['data'] as Map<String, dynamic>);
  });

  Future<Property> rejectProperty(String id, String reason) =>
      _moderate(() async {
        final response = await _dioClient.dio.post(
          ApiEndpoints.adminPropertyReject(id),
          data: {'reason': reason},
        );
        return Property.fromJson(response.data['data'] as Map<String, dynamic>);
      });

  Future<LodgingListResponse> fetchLodgings({
    int page = 1,
    String? status,
  }) async {
    final response = await _dioClient.dio.get(
      ApiEndpoints.adminLodgings,
      queryParameters: {'page': page, if (status != null) 'status': status},
      options: Options(
        extra: const CacheOptions(
          store: null,
          policy: CachePolicy.noCache,
        ).toExtra(),
      ),
    );
    return LodgingListResponse.fromJson(response.data as Map<String, dynamic>);
  }

  Future<Lodging> approveLodging(String id) => _moderate(() async {
    final response = await _dioClient.dio.post(
      ApiEndpoints.adminLodgingApprove(id),
    );
    return _lodgingDecision(response.data, id, 'approved');
  });

  Future<Lodging> rejectLodging(String id, String reason) =>
      _moderate(() async {
        final response = await _dioClient.dio.post(
          ApiEndpoints.adminLodgingReject(id),
          data: {'reason': reason},
        );
        return _lodgingDecision(response.data, id, 'rejected');
      });

  /// Turns transport errors from listing decisions into [ModerationFailure],
  /// keeping the server's safe message and whether verification blocks it.
  Future<T> _moderate<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on DioException catch (error) {
      final body = error.response?.data;
      final errors = body is Map ? body['errors'] : null;
      throw ModerationFailure(
        ApiErrorHandler.getErrorMessage(error),
        statusCode: error.response?.statusCode,
        needsVerification:
            error.response?.statusCode == 422 &&
            errors is Map &&
            errors.containsKey('verification'),
      );
    }
  }

  Lodging _lodgingDecision(dynamic payload, String id, String status) {
    final raw = payload is Map ? (payload['data'] ?? payload) : null;
    if (raw is! Map) {
      throw const FormatException(
        'The server did not confirm the lodging decision. Refresh before trying again.',
      );
    }
    final lodging = Lodging.fromJson(Map<String, dynamic>.from(raw));
    if (lodging.id != id || lodging.status != status) {
      throw const FormatException(
        'The server did not confirm the lodging decision. Refresh before trying again.',
      );
    }
    return lodging;
  }
}
