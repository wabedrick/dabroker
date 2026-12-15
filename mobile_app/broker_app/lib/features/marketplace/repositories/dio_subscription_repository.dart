import 'package:dio/dio.dart';
import '../../../core/utils/api_error_handler.dart';
import '../models/subscription.dart';
import 'subscription_repository.dart';

class DioSubscriptionRepository implements SubscriptionRepository {
  DioSubscriptionRepository(this._dio);
  final Dio _dio;

  Map<String, Object> _scope(SubscriptionScope scope) => {
    'country': scope.country,
    if (scope.organization != null) 'organization': scope.organization!,
  };

  Future<T> _request<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on DioException catch (error) {
      throw SubscriptionFailure(
        ApiErrorHandler.getErrorMessage(error),
        statusCode: error.response?.statusCode,
      );
    } on FormatException {
      throw const SubscriptionFailure(
        'Could not read subscription information. Please refresh and try again.',
      );
    }
  }

  @override
  Future<SubscriptionOverview> overview(SubscriptionScope scope) => _request(
    () async {
      final response = await _dio.get<Object?>(
        '/marketplace/subscriptions/overview',
        queryParameters: _scope(scope),
      );
      final body = _map(_map(response.data)['data']);
      if (!body.containsKey('current_plan')) throw const FormatException();
      final plan = body['current_plan'] == null
          ? null
          : _map(body['current_plan']);
      final next = body['next_plan'] == null ? null : _map(body['next_plan']);
      final listings = _map(body['listings']);
      final boosts = _map(body['boosts']);
      final features = body['available_features'] ?? const [];
      if (features is! List || features.any((value) => value is! String)) {
        throw const FormatException();
      }
      return SubscriptionOverview(
        countryName: _text(_map(body['country'])['name']),
        plan: plan == null
            ? null
            : SubscriptionPlan(
                id: plan['public_id'] == null ? null : _text(plan['public_id']),
                name: _text(plan['name']),
                status: _text(plan['status']),
                endsAt: _date(plan['ends_at']),
                accessUntil: _date(plan['access_until']),
                cancelledAt: _date(plan['cancelled_at']),
                prioritySearch: _bool(plan['priority_search']),
              ),
        nextPlan: next == null
            ? null
            : UpcomingSubscriptionPlan(
                name: _text(next['name']),
                startsAt: _date(next['starts_at']),
              ),
        listings: SubscriptionListingAllowance(
          used: _int(listings['used']),
          limit: _nullableInt(listings['limit']),
          remaining: _nullableInt(listings['remaining']),
          enforced: _bool(listings['enforced']),
          overLimit: _bool(listings['over_limit']),
        ),
        boosts: SubscriptionBoostAllowance(
          used: _int(boosts['used']),
          allowance: _int(boosts['allowance']),
          remaining: _int(boosts['remaining']),
          enabled: _bool(boosts['enabled']),
          resetsAt: _date(boosts['resets_at']),
        ),
        features: features.cast<String>(),
        checkoutAvailable: _bool(body['checkout_available']),
      );
    },
  );

  @override
  Future<SubscriptionHistoryPage> history(
    SubscriptionScope scope, {
    required int page,
  }) => _request(() async {
    final response = await _dio.get<Object?>(
      '/marketplace/subscriptions',
      queryParameters: {..._scope(scope), 'page': page},
    );
    final body = _map(response.data);
    final entries = _list(body['data']);
    final lastPage = _int(body['last_page'] ?? 1);
    if (lastPage < 1) throw const FormatException();
    return SubscriptionHistoryPage(
      lastPage: lastPage,
      entries: entries.map((value) {
        final item = _map(value);
        return SubscriptionHistoryEntry(
          id: _text(item['public_id']),
          planName: _text(item['plan_name']),
          country: _text(item['country_code']),
          status: _text(item['status']),
          endsAt: _date(item['ends_at']),
          graceEndsAt: _date(item['grace_ends_at']),
          cancelledAt: _date(item['cancelled_at']),
          canCancel: _bool(item['can_cancel'], fallback: true),
        );
      }),
    );
  });

  @override
  Future<void> cancel(String id) => _request(() async {
    await _dio.post<Object?>(
      '/marketplace/subscriptions/${Uri.encodeComponent(id)}/cancel',
    );
  });

  @override
  Future<SubscriptionListingOptions> listingOptions(SubscriptionScope scope) =>
      _request(() async {
        final response = await _dio.get<Object?>(
          '/marketplace/subscriptions/listing-selection',
          queryParameters: _scope(scope),
        );
        final body = _map(_map(response.data)['data']);
        final listings = _list(body['properties']).map((value) {
          final item = _map(value);
          return SubscriptionListing(
            id: _text(item['id']),
            title: _text(item['title']),
            available: _bool(item['is_available']),
          );
        }).toList();
        if (listings.map((item) => item.id).toSet().length != listings.length) {
          throw const FormatException();
        }
        return SubscriptionListingOptions(
          limit: _nullableInt(body['limit']),
          listings: listings,
        );
      });

  @override
  Future<void> selectListings(SubscriptionScope scope, List<String> ids) =>
      _request(() async {
        await _dio.put<Object?>(
          '/marketplace/subscriptions/listing-selection',
          data: {..._scope(scope), 'properties': List<String>.of(ids)},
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

  static int _int(Object? value) {
    final parsed = switch (value) {
      int n => n,
      String n => int.tryParse(n),
      _ => null,
    };
    if (parsed != null && parsed >= 0) return parsed;
    throw const FormatException();
  }

  static int? _nullableInt(Object? value) => value == null ? null : _int(value);
  static bool _bool(Object? value, {bool fallback = false}) {
    if (value == null) return fallback;
    if (value is bool) return value;
    throw const FormatException();
  }

  static DateTime? _date(Object? value) {
    if (value == null) return null;
    if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed;
    }
    throw const FormatException();
  }
}
