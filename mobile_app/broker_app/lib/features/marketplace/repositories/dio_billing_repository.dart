import 'package:dio/dio.dart';

import '../../../core/utils/api_error_handler.dart';
import '../models/billing.dart';
import '../models/marketplace_money.dart';
import 'billing_repository.dart';

class DioBillingRepository implements BillingRepository {
  DioBillingRepository(this._dio);
  final Dio _dio;

  Future<T> _request<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on DioException catch (error) {
      throw BillingFailure(
        ApiErrorHandler.getErrorMessage(error),
        statusCode: error.response?.statusCode,
      );
    } on FormatException {
      throw const BillingFailure(
        'Could not read the payment record. Please refresh and try again.',
      );
    }
  }

  @override
  Future<BillingPage> history({required int page}) => _request(() async {
    final response = await _dio.get<Object?>(
      '/marketplace/payments',
      queryParameters: {'page': page},
    );
    final body = _map(response.data);
    final items = body['data'];
    if (items is! List) throw const FormatException('Invalid payment list');
    final lastPage = _integer(body['last_page'] ?? 1);
    if (lastPage < 1) throw const FormatException('Invalid payment page');
    return BillingPage(
      payments: items.map((item) => _payment(_map(item))),
      lastPage: lastPage,
    );
  });

  @override
  Future<BillingReceipt> receipt(String id) => _request(() async {
    final response = await _dio.get<Object?>(
      '/marketplace/payments/${Uri.encodeComponent(id)}',
    );
    final body = _map(_map(response.data)['data']);
    final payment = _payment(body, requireProvider: false);
    if (payment.id != id) {
      throw const FormatException('Invalid payment reference');
    }
    final refunds = body['refunds'] ?? const [];
    if (refunds is! List) throw const FormatException('Invalid refunds');
    return BillingReceipt(
      payment: payment,
      refunded: _money(body, body['refunded_minor'] ?? 0),
      sandbox: _boolean(body['sandbox'], fallback: false),
      canCancel: _boolean(body['can_cancel'], fallback: true),
      refunds: refunds.map((item) {
        final refund = _map(item);
        return BillingRefund(
          amount: _money(body, refund['amount_minor'] ?? 0),
          reason: _text(refund['reason']),
        );
      }),
    );
  });

  @override
  Future<void> cancel(String id) => _request(() async {
    await _dio.post<Object?>(
      '/marketplace/payments/${Uri.encodeComponent(id)}/cancel',
    );
  });

  static BillingPayment _payment(Map body, {bool requireProvider = true}) =>
      BillingPayment(
        id: _text(body['public_id']),
        purpose: _text(body['purpose']),
        status: _text(body['status']),
        provider: body['provider'] == null && !requireProvider
            ? ''
            : _text(body['provider']),
        amount: _money(body, body['amount_minor'] ?? 0),
      );

  static MarketplaceMoney _money(Map body, Object? amount) {
    final decimals = body['currency_decimals'] == null
        ? null
        : _integer(body['currency_decimals']);
    if (decimals != null && (decimals < 0 || decimals > 9)) {
      throw const FormatException('Invalid currency precision');
    }
    final units = switch (amount) {
      int value => BigInt.from(value),
      String value when RegExp(r'^-?\d+$').hasMatch(value) => BigInt.parse(
        value,
      ),
      _ => throw const FormatException('Invalid payment amount'),
    };
    return MarketplaceMoney(
      minorUnits: units,
      currency: _text(body['currency']),
      decimals: decimals,
    );
  }

  static Map _map(Object? value) {
    if (value is Map) return value;
    throw const FormatException('Invalid payment response');
  }

  static String _text(Object? value) {
    if (value is String && value.isNotEmpty) return value;
    throw const FormatException('Invalid payment field');
  }

  static int _integer(Object? value) {
    if (value is int) return value;
    if (value is String) {
      final parsed = int.tryParse(value);
      if (parsed != null) return parsed;
    }
    throw const FormatException('Invalid payment number');
  }

  static bool _boolean(Object? value, {required bool fallback}) {
    if (value == null) return fallback;
    if (value is bool) return value;
    throw const FormatException('Invalid payment flag');
  }
}
