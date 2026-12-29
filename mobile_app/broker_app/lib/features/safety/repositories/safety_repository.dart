import 'package:broker_app/core/errors/request_failure.dart';
import 'package:dio/dio.dart';

import '../models/blocked_person.dart';
import '../models/report_subject.dart';

/// Reports, blocks and policy agreement. Failures are [RequestFailure]s.
abstract interface class SafetyRepository {
  /// Returns the server's confirmation.
  Future<String> report(
    ReportSubject subject,
    ReportReason reason, {
    String? details,
  });

  Future<void> block(int userId);
  Future<void> unblock(int userId);
  Future<List<BlockedPerson>> blockedPeople();

  /// Agrees to the terms that are current now.
  Future<void> acceptPolicies();
}

class DioSafetyRepository implements SafetyRepository {
  DioSafetyRepository(this._dio);
  final Dio _dio;

  Future<T> _run<T>(Future<T> Function() request) async {
    try {
      return await request();
    } catch (error) {
      throw RequestFailure.from(error);
    }
  }

  @override
  Future<String> report(
    ReportSubject subject,
    ReportReason reason, {
    String? details,
  }) => _run(() async {
    final text = details?.trim() ?? '';
    final response = await _dio.post<Map<String, dynamic>>(
      '/reports',
      data: {
        'type': subject.type,
        'id': subject.id,
        'reason': reason.name,
        if (text.isNotEmpty) 'details': text,
      },
    );
    return response.data?['message'] as String? ?? 'Report received.';
  });

  @override
  Future<void> block(int userId) =>
      _run(() => _dio.post<Object?>('/blocks', data: {'user_id': userId}));

  @override
  Future<void> unblock(int userId) =>
      _run(() => _dio.delete<Object?>('/blocks/$userId'));

  @override
  Future<List<BlockedPerson>> blockedPeople() => _run(() async {
    final people = <BlockedPerson>[];
    var page = 1, last = 1;
    do {
      final response = await _dio.get<Map<String, dynamic>>(
        '/blocks',
        queryParameters: {'page': page},
      );
      final body = response.data!;
      people.addAll([
        for (final item in body['data'] as List)
          BlockedPerson.fromJson(item as Map<String, dynamic>),
      ]);
      final meta = body['meta'] is Map ? body['meta'] as Map : body;
      last = (meta['last_page'] as num?)?.toInt() ?? 1;
    } while (page++ < last);
    return people;
  });

  @override
  Future<void> acceptPolicies() => _run(() async {
    final current = await _dio.get<Map<String, dynamic>>('/policies');
    await _dio.post<Object?>(
      '/policies/accept',
      data: {'version': (current.data!['data'] as Map)['version']},
    );
  });
}
