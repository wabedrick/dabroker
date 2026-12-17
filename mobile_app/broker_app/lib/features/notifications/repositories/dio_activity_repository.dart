import 'package:dio/dio.dart';
import '../../../core/utils/api_error_handler.dart';
import '../models/account_activity.dart';
import 'activity_repository.dart';

class DioActivityRepository implements ActivityRepository {
  DioActivityRepository(this._dio);
  final Dio _dio;

  Future<T> _request<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on DioException catch (error) {
      throw ActivityFailure(ApiErrorHandler.getErrorMessage(error));
    } on FormatException {
      throw const ActivityFailure(
        'Could not read your notifications. Please refresh and try again.',
      );
    }
  }

  @override
  Future<AccountActivityPage> fetch({int page = 1}) => _request(() async {
    final response = await _dio.get<Object?>(
      '/notifications',
      queryParameters: {'page': page},
    );
    final body = _map(response.data);
    final data = body['data'];
    if (data is! List) throw const FormatException();
    final meta = _map(
      body['meta'] ?? const {'current_page': 1, 'last_page': 1},
    );
    final current = meta['current_page'], last = meta['last_page'];
    if (current is! int || last is! int || current < 1 || last < 1) {
      throw const FormatException();
    }
    return AccountActivityPage(
      page: current,
      lastPage: last,
      items: data.map((value) => _activity(_map(value))),
    );
  });

  static AccountActivity _activity(Map item) {
    final target = item['target'];
    ActivityTarget? parsedTarget;
    if (target is Map) {
      final kind = target['kind'], id = target['id'];
      if (kind is String && id is String && kind.isNotEmpty && id.isNotEmpty) {
        parsedTarget = (kind: kind, id: id);
      }
    } else if (target != null) {
      throw const FormatException();
    }
    final created = DateTime.tryParse(_text(item['created_at']));
    if (created == null) throw const FormatException();
    final read = item['read_at'];
    if (read != null && read is! String) throw const FormatException();
    final title = item['title'], body = item['body'];
    return AccountActivity(
      id: _text(item['id']),
      type: _text(item['type']),
      title: title is String && title.trim().isNotEmpty ? title : 'Update',
      body: body is String ? body : '',
      createdAt: created.toLocal(),
      target: parsedTarget,
      readAt: read == null
          ? null
          : DateTime.tryParse(read as String)?.toLocal(),
    );
  }

  @override
  Future<void> markRead(String id) => _request(() async {
    await _dio.post<Object?>('/notifications/${Uri.encodeComponent(id)}/read');
  });

  @override
  Future<void> markAllRead() => _request(() async {
    await _dio.post<Object?>('/notifications/read-all');
  });

  static Map _map(Object? value) {
    if (value is Map) return value;
    throw const FormatException();
  }

  static String _text(Object? value) {
    if (value is String && value.trim().isNotEmpty) return value;
    throw const FormatException();
  }
}
