import 'package:dio/dio.dart';
import '../../../core/utils/api_error_handler.dart';
import '../models/organization.dart';
import 'organization_repository.dart';

class DioOrganizationRepository implements OrganizationRepository {
  DioOrganizationRepository(this._dio);
  final Dio _dio;

  static const _base = '/marketplace/organizations';
  static String _members(String id) =>
      '$_base/${Uri.encodeComponent(id)}/members';
  static const _invitations = '/marketplace/organization-invitations';
  static String _answer(String id, String action) =>
      '$_invitations/${Uri.encodeComponent(id)}/$action';

  Future<T> _request<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on DioException catch (error) {
      throw OrganizationFailure(ApiErrorHandler.getErrorMessage(error));
    } on FormatException {
      throw const OrganizationFailure(
        'Could not read organization records. Please refresh and try again.',
      );
    }
  }

  Future<OrganizationPage<T>> _page<T>(
    String path,
    int page,
    T Function(Map item) parse,
  ) => _request(() async {
    final response = await _dio.get<Object?>(
      path,
      queryParameters: {'page': page},
    );
    final body = _map(response.data);
    final data = body['data'];
    if (data is! List) throw const FormatException();
    final current = body['current_page'] ?? page;
    if (current is! int || current < 1) throw const FormatException();
    return OrganizationPage(
      items: data.map((value) => parse(_map(value))),
      page: current,
      hasNext: body['next_page_url'] != null,
    );
  });

  @override
  Future<OrganizationPage<OrganizationSummary>> organizations({int page = 1}) =>
      _page(
        _base,
        page,
        (item) => OrganizationSummary(
          id: _text(item['id']),
          name: _text(item['legal_name']),
          isRepresentative: _flag(item['is_representative']),
          canList: _flag(item['can_list']),
        ),
      );

  @override
  Future<OrganizationPage<OrganizationMember>> members(
    String organizationId, {
    int page = 1,
  }) => _page(_members(organizationId), page, (item) {
    final id = item['user_id'];
    if (id is! int || id < 1) throw const FormatException();
    final status = item['status'];
    if (status != null && status != 'accepted' && status != 'pending') {
      throw const FormatException();
    }
    return OrganizationMember(
      userId: id,
      name: _text(item['name']),
      pending: status == 'pending',
    );
  });

  @override
  Future<OrganizationPage<OrganizationInvitation>> invitations({
    int page = 1,
  }) => _page(
    _invitations,
    page,
    (item) => OrganizationInvitation(
      id: _text(item['id']),
      name: _text(item['legal_name']),
    ),
  );

  @override
  Future<void> acceptInvitation(String organizationId) => _request(() async {
    await _dio.post<Object?>(_answer(organizationId, 'accept'));
  });

  @override
  Future<void> declineInvitation(String organizationId) => _request(() async {
    await _dio.post<Object?>(_answer(organizationId, 'decline'));
  });

  @override
  Future<void> register(String legalName) => _request(() async {
    await _dio.post<Object?>(_base, data: {'legal_name': legalName.trim()});
  });

  @override
  Future<void> addMember(String organizationId, int userId) =>
      _request(() async {
        await _dio.post<Object?>(
          _members(organizationId),
          data: {'user_id': userId},
        );
      });

  @override
  Future<void> revokeMember(String organizationId, int userId) =>
      _request(() async {
        await _dio.delete<Object?>('${_members(organizationId)}/$userId');
      });

  static Map _map(Object? value) {
    if (value is Map) return value;
    throw const FormatException();
  }

  static String _text(Object? value) {
    if (value is String && value.trim().isNotEmpty) return value;
    throw const FormatException();
  }

  static bool _flag(Object? value) {
    if (value == null || value is bool) return value == true;
    throw const FormatException();
  }
}
