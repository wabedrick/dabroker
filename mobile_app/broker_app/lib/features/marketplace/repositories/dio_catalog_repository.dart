import 'package:dio/dio.dart';
import '../../../core/utils/api_error_handler.dart';
import '../models/marketplace_catalog.dart';
import '../models/subscription.dart';
import 'catalog_repository.dart';

class DioCatalogRepository implements CatalogRepository {
  DioCatalogRepository(this._dio);
  final Dio _dio;

  Future<T> _request<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on DioException catch (error) {
      throw CatalogFailure(
        ApiErrorHandler.getErrorMessage(error),
        statusCode: error.response?.statusCode,
      );
    } on FormatException {
      throw const CatalogFailure(
        'Could not read the offers. Please refresh and try again.',
      );
    }
  }

  @override
  Future<List<CatalogMarket>> countries() => _request(() async {
    final response = await _dio.get<Object?>('/marketplace/countries');
    final markets = _list(_map(response.data)['data']).map((value) {
      final market = _map(value);
      return CatalogMarket(
        code: _text(market['code']),
        name: _text(market['name']),
      );
    }).toList();
    if (markets.map((market) => market.code).toSet().length != markets.length) {
      throw const FormatException();
    }
    return List.unmodifiable(markets);
  });

  @override
  Future<MarketplaceCatalog> catalog(String country) => _request(() async {
    final response = await _dio.get<Object?>(
      '/marketplace/catalog/${Uri.encodeComponent(country)}',
    );
    final body = _map(_map(response.data)['data']);
    final offers = _list(body['offers']).map((value) {
      final offer = _map(value);
      final terms = _map(offer['terms']);
      final features = _list(
        offer['available_features'] ?? terms['features'] ?? const [],
      );
      final annual = offer['annual_price_minor'];
      return CatalogOffer(
        code: offer['code'] == null ? null : _text(offer['code']),
        name: _text(offer['name']),
        kind: _text(offer['kind']),
        price: _amount(offer['effective_price_minor'] ?? offer['price_minor']),
        annualPrice: annual == null
            ? null
            : _amount(offer['effective_annual_price_minor'] ?? annual),
        activeListings: terms['active_listings'] == null
            ? null
            : _int(terms['active_listings']),
        monthlyBoosts: _int(terms['monthly_boosts'] ?? 0),
        staffAccounts: _int(terms['staff_accounts'] ?? 0),
        trialDays: _int(terms['trial_days'] ?? 0),
        durationDays: _int(terms['duration_days'] ?? 0),
        features: features.map(_text),
      );
    }).toList();
    final codes = offers
        .map((offer) => offer.code)
        .whereType<String>()
        .toList();
    if (codes.toSet().length != codes.length) throw const FormatException();
    final market = _map(body['country']);
    CatalogCurrency? currency;
    if (market.isNotEmpty) {
      final decimals = _int(market['currency_decimals']);
      if (decimals > 9) throw const FormatException();
      currency = CatalogCurrency(
        symbol: _text(market['currency_symbol']),
        decimals: decimals,
      );
    }
    if (offers.isNotEmpty && currency == null) throw const FormatException();
    final flags = _map(body['configured_features'] ?? const {});
    return MarketplaceCatalog(
      currency: currency,
      offers: offers,
      promotionsEnabled: _bool(flags['included_property_boosts']),
      enforcementEnabled: _bool(flags['subscription_enforcement']),
      purchasesEnabled: _bool(flags['subscription_purchases']),
      checkoutAvailable: _bool(body['checkout_available']),
      sandboxCheckoutAvailable: _bool(body['sandbox_checkout_available']),
    );
  });

  @override
  Future<void> checkout(
    SubscriptionScope scope, {
    required String plan,
    required SubscriptionInterval interval,
    required String idempotencyKey,
  }) => _request(() async {
    await _dio.post<Object?>(
      '/marketplace/subscription-checkouts',
      data: {
        'country': scope.country,
        'plan': plan,
        'interval': interval.name,
        if (scope.organization != null) 'organization': scope.organization,
        'idempotency_key': idempotencyKey,
      },
    );
  });

  @override
  Future<void> startTrial({required String country, required String plan}) =>
      _request(() async {
        await _dio.post<Object?>(
          '/marketplace/subscriptions/trial',
          data: {'country': country, 'plan': plan},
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

  static BigInt _amount(Object? value) {
    final amount = switch (value) {
      int n => BigInt.from(n),
      String n when RegExp(r'^\d+$').hasMatch(n) => BigInt.parse(n),
      _ => null,
    };
    if (amount != null && !amount.isNegative) return amount;
    throw const FormatException();
  }

  static int _int(Object? value) {
    final number = switch (value) {
      int n => n,
      String n => int.tryParse(n),
      _ => null,
    };
    if (number != null && number >= 0) return number;
    throw const FormatException();
  }

  static bool _bool(Object? value) {
    if (value == null) return false;
    if (value is bool) return value;
    throw const FormatException();
  }
}
