import 'package:dio/dio.dart';
import '../../../core/utils/api_error_handler.dart';
import '../models/marketplace_money.dart';
import '../models/promotion.dart';
import 'promotion_repository.dart';

class DioPromotionRepository implements PromotionRepository {
  DioPromotionRepository(this._dio);
  final Dio _dio;
  String _property(String id) =>
      '/marketplace/properties/${Uri.encodeComponent(id)}';

  Future<T> _request<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on DioException catch (error) {
      throw PromotionFailure(
        ApiErrorHandler.getErrorMessage(error),
        statusCode: error.response?.statusCode,
      );
    } on FormatException {
      throw const PromotionFailure(
        'Could not read promotion information. Please refresh and try again.',
      );
    }
  }

  @override
  Future<PromotionCatalog> catalog(String propertyId) => _request(() async {
    final response = await _dio.get<Object?>(
      '${_property(propertyId)}/promotion-catalog',
    );
    final body = _map(_map(response.data)['data']);
    final boost = _map(body['included_boost'] ?? const {});
    final offers = _list(body['offers'] ?? const []);
    final country = _map(body['country'] ?? const {});
    final packages = offers.map((value) {
      final offer = _map(value);
      final terms = _map(offer['terms']);
      final decimals = country['currency_decimals'] == null
          ? null
          : _int(country['currency_decimals']);
      if (decimals != null && decimals > 9) throw const FormatException();
      final duration = _int(terms['duration_days']);
      if (duration < 1) throw const FormatException();
      return PromotionPackage(
        code: _text(offer['code']),
        name: _text(offer['name']),
        price: MarketplaceMoney(
          minorUnits: _amount(offer['price_minor']),
          currency: _text(country['currency']),
          decimals: decimals,
        ),
        durationDays: duration,
        placement: _text(terms['placement']),
      );
    }).toList();
    if (packages.map((item) => item.code).toSet().length != packages.length) {
      throw const FormatException();
    }
    final property = body['property'] == null ? null : _map(body['property']);
    return PromotionCatalog(
      title: property == null ? null : _optionalText(property['title']),
      boost: IncludedBoost(
        canReserve: _bool(boost['can_reserve']),
        remaining: _int(boost['remaining'] ?? 0),
        allowance: _int(boost['allowance'] ?? 0),
        durationDays: _int(boost['duration_days'] ?? 0),
        resetsAt: _date(boost['resets_at']),
        subscriptionEndsAt: _date(boost['subscription_ends_at']),
        planName: _optionalText(boost['plan_name']),
        unavailableReason: _optionalText(boost['unavailable_reason']),
      ),
      packages: packages,
      sandboxCheckoutAvailable: _bool(body['sandbox_checkout_available']),
    );
  });

  @override
  Future<PromotionPage> history(String propertyId, {required int page}) =>
      _request(() async {
        final response = await _dio.get<Object?>(
          '/marketplace/promotions',
          queryParameters: {'property': propertyId, 'page': page},
        );
        final body = _map(response.data);
        final last = _int(body['last_page'] ?? 1);
        if (last < 1) throw const FormatException();
        return PromotionPage(
          page: page,
          lastPage: last,
          items: _list(body['data']).map((value) {
            final item = _map(value);
            return PromotionCampaign(
              id: _text(item['public_id']),
              state: _text(item['state']),
              startsAt: _date(item['starts_at']),
              endsAt: _date(item['ends_at']),
              impressions: _int(item['impressions'] ?? 0),
              views: _int(item['views'] ?? 0),
              enquiries: _int(item['enquiries'] ?? 0),
            );
          }),
        );
      });

  @override
  Future<void> reserve(
    String propertyId, {
    required String key,
    DateTime? start,
  }) => _request(() async {
    await _dio.post<Object?>(
      '${_property(propertyId)}/included-boost',
      data: {
        'idempotency_key': key,
        if (start != null) 'starts_at': start.toUtc().toIso8601String(),
      },
    );
  });

  @override
  Future<void> checkout(
    String propertyId, {
    required String package,
    required String key,
    DateTime? start,
  }) => _request(() async {
    await _dio.post<Object?>(
      '${_property(propertyId)}/promotion-checkouts',
      data: {
        'package': package,
        'idempotency_key': key,
        if (start != null) 'starts_at': start.toUtc().toIso8601String(),
      },
    );
  });

  static Map _map(Object? value) {
    if (value is Map) return value;
    throw const FormatException();
  }

  static List _list(Object? value) {
    if (value is List) return value;
    throw const FormatException();
  }

  static String _text(Object? value) {
    if (value is String && value.trim().isNotEmpty) return value;
    throw const FormatException();
  }

  static String? _optionalText(Object? value) =>
      value == null ? null : _text(value);
  static int _int(Object? value) {
    final number = switch (value) {
      int n => n,
      String n => int.tryParse(n),
      _ => null,
    };
    if (number != null && number >= 0) return number;
    throw const FormatException();
  }

  static BigInt _amount(Object? value) {
    final number = switch (value) {
      int n => BigInt.from(n),
      String n when RegExp(r'^\d+$').hasMatch(n) => BigInt.parse(n),
      _ => null,
    };
    if (number != null && !number.isNegative) return number;
    throw const FormatException();
  }

  static bool _bool(Object? value) {
    if (value == null) return false;
    if (value is bool) return value;
    throw const FormatException();
  }

  static DateTime? _date(Object? value) {
    if (value == null) return null;
    if (value is String) {
      final date = DateTime.tryParse(value);
      if (date != null) return date;
    }
    throw const FormatException();
  }
}
