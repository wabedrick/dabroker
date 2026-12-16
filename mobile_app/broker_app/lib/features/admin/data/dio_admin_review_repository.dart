import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import '../../../core/utils/api_error_handler.dart';
import '../models/admin_review.dart';
import 'admin_review_repository.dart';

class DioAdminReviewRepository implements AdminReviewRepository {
  DioAdminReviewRepository(this._dio);
  final Dio _dio;

  static String _segment(String id) => Uri.encodeComponent(id);

  Future<T> _request<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on DioException catch (error) {
      throw AdminReviewFailure(
        ApiErrorHandler.getErrorMessage(error),
        statusCode: error.response?.statusCode,
      );
    } on FormatException {
      throw const AdminReviewFailure(
        'Could not read the review details. Refresh and try again.',
      );
    }
  }

  @override
  Future<AdminReviewPage> fetch(AdminReviewQuery query) => _request(() async {
    final focused = query.propertyId != null || query.lodgingId != null;
    final response = await _dio.get<Object?>(
      query.deletions
          ? '/admin/deletion-requests'
          : '/admin/marketplace/verifications',
      queryParameters: {
        'page': query.page,
        if (query.propertyId != null) 'property': query.propertyId,
        if (query.lodgingId != null) 'lodging': query.lodgingId,
        if (!focused && query.status != 'all') 'status': query.status,
        if (!query.deletions && query.lodgingId == null && query.kind != 'all')
          'kind': query.kind,
      },
      // Review queues change with every decision; never serve a cached page.
      options: Options(
        extra: const CacheOptions(
          store: null,
          policy: CachePolicy.noCache,
        ).toExtra(),
      ),
    );
    final body = _map(response.data);
    final data = body['data'];
    if (data is! List) throw const FormatException();
    final lastPage = body['last_page'] ?? 1;
    if (lastPage is! int || lastPage < 1) throw const FormatException();
    final owner = body['owner_review'];
    final lodging = body['lodging_review'];
    return AdminReviewPage(
      items: data.map((value) => _item(_map(value), deletion: query.deletions)),
      lastPage: lastPage,
      ownerReview: owner == null ? null : _ownerReview(_map(owner)),
      lodgingReview: lodging == null ? null : _lodgingReview(_map(lodging)),
    );
  });

  static AdminReviewItem _item(Map body, {required bool deletion}) {
    final applicant = _optionalMap(body['applicant']);
    final listing = _optionalMap(body['listing']);
    final requester = _optionalMap(body['requester']);
    final documents = body['documents'] ?? const [];
    if (documents is! List) throw const FormatException();
    final requestedBy = body['requested_by'];
    return AdminReviewItem(
      id: _text(deletion ? body['public_id'] : body['id']),
      kind: _text(deletion ? body['target_type'] : body['kind']),
      status: _text(body['status']),
      submittedBy: _optionalInt(body['submitted_by']),
      verificationMethod: _optionalText(body['verification_method']),
      applicantName: _optionalText(applicant?['name']),
      applicantEmail: _optionalText(applicant?['email']),
      targetLabel: deletion ? _text(body['target_label']) : null,
      requester:
          _optionalText(requester?['name']) ??
          (requestedBy == null ? null : '$requestedBy'),
      listingTitle: _optionalText(listing?['title']),
      note: _optionalText(body['reason']) ?? _optionalText(body['notes']),
      decisionReason: _optionalText(body['decision_reason']),
      documents: documents.map(_text),
    );
  }

  static OwnerReview _ownerReview(Map body) {
    final owner = _map(body['owner']);
    final property = _map(body['property']);
    return OwnerReview(
      ownerId: _optionalInt(owner['id']),
      ownerName: _optionalText(owner['name']) ?? '',
      ownerEmail: _optionalText(owner['email']),
      ownerPhone: _optionalText(owner['phone']),
      ownerStatus: _optionalText(owner['status']),
      ownerEmailVerified: owner['email_verified_at'] != null,
      propertyTitle: _optionalText(property['title']),
      city: _optionalText(property['city']),
      country: _optionalText(property['country']),
      ownerVerified: _flag(body['owner_verified']),
      canReview: _flag(body['can_review']),
      canVerifyInPerson: _flag(body['can_verify_in_person']),
      reviewBlocker: _optionalText(body['review_blocker']),
    );
  }

  static LodgingReview _lodgingReview(Map body) {
    final host = _map(body['host']);
    final lodging = _map(body['lodging']);
    final requirements = body['requirements'] ?? const [];
    if (requirements is! List) throw const FormatException();
    return LodgingReview(
      hostName: _text(host['name']),
      hostEmail: _optionalText(host['email']),
      hostEmailVerified: host['email_verified_at'] != null,
      lodgingTitle: _text(lodging['title']),
      requirements: requirements.map(_text),
      publicationReady: _flag(body['publication_ready']),
      identityVerified: body.containsKey('identity_verified')
          ? _flag(body['identity_verified'])
          : null,
      ownershipVerified: body.containsKey('ownership_verified')
          ? _flag(body['ownership_verified'])
          : null,
      canVerifyInPerson: _flag(body['can_verify_in_person']),
    );
  }

  @override
  Future<void> decide(
    AdminReviewItem item, {
    required bool deletion,
    required String status,
    String? reason,
    bool locationConfirmed = false,
  }) => _request(() async {
    final note = reason?.trim() ?? '';
    await _dio.patch<Object?>(
      deletion
          ? '/admin/deletion-requests/${_segment(item.id)}'
          : '/admin/marketplace/verifications/${_segment(item.id)}',
      data: {
        'status': status,
        if (note.isNotEmpty) 'reason': note,
        if (!deletion) 'location_confirmed': locationConfirmed,
      },
    );
  });

  @override
  Future<EvidenceDocument> evidence(String caseId, String documentId) =>
      _request(() async {
        final response = await _dio.get<List<int>>(
          '/admin/marketplace/verifications/${_segment(caseId)}'
          '/documents/${_segment(documentId)}',
          options: Options(responseType: ResponseType.bytes),
        );
        final bytes = response.data;
        if (bytes == null || bytes.isEmpty) throw const FormatException();
        return EvidenceDocument(bytes);
      });

  @override
  Future<void> verifyInPerson(
    InPersonTarget target, {
    required String reason,
    bool locationConfirmed = false,
  }) => _request(() async {
    await _dio.post<Object?>(
      target.lodging
          ? '/admin/marketplace/lodgings/${_segment(target.id)}/verify-in-person'
          : '/admin/marketplace/properties/${_segment(target.id)}/verify-owner-in-person',
      data: {
        'reason': reason.trim(),
        'in_person_confirmed': true,
        if (target.lodging) 'location_confirmed': locationConfirmed,
      },
    );
  });

  static Map _map(Object? value) {
    if (value is Map) return value;
    throw const FormatException();
  }

  static Map? _optionalMap(Object? value) => value == null ? null : _map(value);

  static String _text(Object? value) {
    if (value is String && value.trim().isNotEmpty) return value;
    throw const FormatException();
  }

  static String? _optionalText(Object? value) {
    if (value == null) return null;
    if (value is! String) throw const FormatException();
    return value.trim().isEmpty ? null : value;
  }

  static int? _optionalInt(Object? value) {
    if (value == null || value is int) return value as int?;
    throw const FormatException();
  }

  static bool _flag(Object? value) {
    if (value == null || value is bool) return value == true;
    throw const FormatException();
  }
}
