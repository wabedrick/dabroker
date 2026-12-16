import 'dart:io';
import 'package:dio/dio.dart';
import '../../../core/utils/api_error_handler.dart';
import '../models/marketplace_verification.dart';
import 'verification_repository.dart';

class DioVerificationRepository implements VerificationRepository {
  DioVerificationRepository(
    this._dio, {
    Future<MultipartFile> Function(EvidenceFile file)? readFile,
  }) : _readFile = readFile ?? _fromDisk;
  final Dio _dio;
  final Future<MultipartFile> Function(EvidenceFile file) _readFile;

  static Future<MultipartFile> _fromDisk(EvidenceFile file) =>
      MultipartFile.fromFile(file.path, filename: file.name);

  Future<T> _request<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on DioException catch (error) {
      final body = error.response?.data;
      final errors = body is Map ? body['errors'] : null;
      throw VerificationFailure(
        ApiErrorHandler.getErrorMessage(error),
        statusCode: error.response?.statusCode,
        consentExpired: errors is Map && errors.containsKey('consent_version'),
      );
    } on FormatException {
      throw const VerificationFailure(
        'Could not read verification information. Please refresh and try again.',
      );
    }
  }

  @override
  Future<VerificationOverview> overview() => _request(() async {
    final response = await _dio.get<Object?>('/marketplace/verifications');
    final body = _map(response.data);
    final ownerVerified = body['owner_verified'];
    if (ownerVerified is! bool) throw const FormatException();
    final data = body['data'];
    if (data is! List) throw const FormatException();
    final contacts = body['contact_verified'] ?? const {};
    if (contacts is! Map) throw const FormatException();
    final email = contacts['email'] ?? false;
    if (email is! bool) throw const FormatException();
    final policy = body['evidence_policy'];
    return VerificationOverview(
      ownerVerified: ownerVerified,
      emailVerified: email,
      policy: policy == null ? null : _policy(_map(policy)),
      cases: data.map((value) {
        final item = _map(value);
        final id = item['id'];
        final reason = item['decision_reason'];
        if (id != null && id is! String) throw const FormatException();
        if (reason != null && reason is! String) throw const FormatException();
        return VerificationCase(
          id: id as String?,
          kind: _text(item['kind']),
          status: _text(item['status']),
          decisionReason: (reason as String?)?.trim().isEmpty ?? true
              ? null
              : reason,
        );
      }).toList(),
    );
  });

  static EvidencePolicy _policy(Map body) {
    final days = body['retention_days'];
    if (days is! int || days < 1) throw const FormatException();
    return EvidencePolicy(version: _text(body['version']), retentionDays: days);
  }

  @override
  Future<EvidenceRequirements> requirements(
    VerificationKind kind,
    String subject,
  ) => _request(() async {
    if (!kind.hasListingRequirements) {
      throw ArgumentError.value(kind, 'kind');
    }
    final response = await _dio.get<Object?>(
      '/marketplace/ownership-requirements/${kind.apiValue}/'
      '${Uri.encodeComponent(subject)}',
    );
    final rule = _map(_map(response.data)['data']);
    final minimum = rule['minimum_documents'];
    final maximum = rule['maximum_documents'] ?? 4;
    if (minimum is! int || maximum is! int) throw const FormatException();
    if (minimum < 1 || maximum < minimum) throw const FormatException();
    final accepted = rule['accepted_evidence'] ?? const [];
    if (accepted is! List) throw const FormatException();
    return EvidenceRequirements(
      minimumDocuments: minimum,
      maximumDocuments: maximum,
      acceptedEvidence: accepted.map(_text),
      instructions: _text(rule['instructions']),
    );
  });

  @override
  Future<void> sendEmailCode() => _request(() async {
    await _dio.post<Object?>(
      '/marketplace/contact/send',
      data: {'channel': 'email'},
    );
  });

  @override
  Future<void> verifyEmail(String code) => _request(() async {
    await _dio.post<Object?>(
      '/marketplace/contact/verify',
      data: {'channel': 'email', 'code': code},
    );
  });

  @override
  Future<void> submit(
    VerificationTarget target, {
    required String consentVersion,
    required List<EvidenceFile> documents,
  }) async {
    final files = <MapEntry<String, MultipartFile>>[];
    try {
      for (final file in documents) {
        files.add(MapEntry('documents[]', await _readFile(file)));
      }
    } on FileSystemException {
      throw const VerificationFailure(
        'Could not read the selected photos. Choose them again and retry.',
      );
    }
    final form = FormData.fromMap({
      'kind': target.kind.apiValue,
      'consent': '1',
      'consent_version': consentVersion,
      if (target.subject != null) 'subject': target.subject,
      if (target.employeeId != null) 'employee_id': target.employeeId,
    });
    form.files.addAll(files);
    await _request(
      () => _dio.post<Object?>('/marketplace/verifications', data: form),
    );
  }

  static Map _map(Object? value) {
    if (value is Map) return value;
    throw const FormatException();
  }

  static String _text(Object? value) {
    if (value is String && value.trim().isNotEmpty) return value;
    throw const FormatException();
  }
}
