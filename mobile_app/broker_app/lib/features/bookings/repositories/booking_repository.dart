import 'package:broker_app/core/errors/request_failure.dart';
import 'package:broker_app/data/models/booking.dart';
import 'package:broker_app/data/models/booking_payment.dart';
import 'package:broker_app/data/models/payout_account.dart';
import 'package:broker_app/features/bookings/repositories/booking_api_client.dart';

class BookingRepository {
  final BookingApiClient _apiClient;

  BookingRepository(this._apiClient);

  Future<Booking> getBooking(String id) async {
    try {
      final response = await _apiClient.getBookingRaw(id);
      return Booking.fromJson(response['data'] as Map<String, dynamic>);
    } catch (error) {
      throw RequestFailure.from(error);
    }
  }

  Future<BookingPage> getPage({required bool host, required int page}) async {
    try {
      final response = host
          ? await _apiClient.getHostBookingsRaw(page: page)
          : await _apiClient.getMyBookingsRaw(page: page);
      final items = (response['data'] as List)
          .map((raw) => Booking.fromJson(Map<String, dynamic>.from(raw as Map)))
          .toList();
      final meta = response['meta'] as Map?;
      return BookingPage(
        items,
        (meta?['current_page'] as num?)?.toInt() ?? page,
        (meta?['last_page'] as num?)?.toInt() ?? page,
      );
    } catch (error) {
      throw RequestFailure.from(error);
    }
  }

  /// Opens a payment page. Its address is null when the booking is already paid.
  Future<({BookingPayment payment, Uri? page})> openPayment(String id) async {
    try {
      final response = await _apiClient.openPaymentRaw(id);
      final data = response['data'] as Map<String, dynamic>;
      final url = data['checkout_url'] as String?;
      return (
        payment: BookingPayment.fromJson(data),
        page: url == null ? null : _paymentPage(url),
      );
    } catch (error) {
      throw RequestFailure.from(error);
    }
  }

  /// Asks the server to check with the payment provider.
  Future<BookingPayment> verifyPayment(String id) =>
      _payment(() => _apiClient.verifyPaymentRaw(id));

  Future<BookingPayment> confirmArrival(String id) =>
      _payment(() => _apiClient.confirmArrivalRaw(id));

  /// Holds the host's payout until staff have decided.
  Future<BookingPayment> reportProblem(String id, String problem) =>
      _payment(() => _apiClient.reportProblemRaw(id, {'problem': problem}));

  Future<BookingPayment> _payment(Future<dynamic> Function() request) async {
    try {
      final response = await request();
      return BookingPayment.fromJson(response['data'] as Map<String, dynamic>);
    } catch (error) {
      throw RequestFailure.from(error);
    }
  }

  /// Null when the host has not said where to be paid.
  Future<PayoutAccount?> getPayoutAccount() async {
    try {
      final response = await _apiClient.getPayoutAccountRaw();
      final data = response['data'] as Map<String, dynamic>?;
      return data == null ? null : PayoutAccount.fromJson(data);
    } catch (error) {
      throw RequestFailure.from(error);
    }
  }

  Future<PayoutAccount> savePayoutAccount(PayoutAccount account) async {
    try {
      final response = await _apiClient.savePayoutAccountRaw(account.toJson());
      return PayoutAccount.fromJson(response['data'] as Map<String, dynamic>);
    } catch (error) {
      throw RequestFailure.from(error);
    }
  }

  /// People type card details here, so no other site may ever be opened.
  static Uri _paymentPage(String url) {
    final uri = Uri.parse(url);
    if (uri.scheme != 'https' || !uri.host.endsWith('.flutterwave.com')) {
      throw const FormatException('The payment page could not be opened.');
    }
    return uri;
  }

  Future<Booking> createBooking(Map<String, dynamic> data) async {
    try {
      final response = await _apiClient.createBookingRaw(data);
      return Booking.fromJson(response['data'] as Map<String, dynamic>);
    } catch (e) {
      throw RequestFailure.from(e);
    }
  }

  Future<List<Booking>> getMyBookings() async {
    try {
      final response = await _apiClient.getMyBookingsRaw();
      final List<dynamic> data = response['data'];
      return data
          .map((json) => Booking.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      throw RequestFailure.from(e);
    }
  }

  Future<List<Booking>> getHostBookings() async {
    try {
      final response = await _apiClient.getHostBookingsRaw();
      final List<dynamic> data = response['data'];
      return data
          .map((json) => Booking.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      throw RequestFailure.from(e);
    }
  }

  Future<Booking> updateBookingStatus(
    String id,
    String status, {
    String? reason,
  }) async {
    try {
      final response = await _apiClient.updateBookingStatusRaw(id, {
        'status': status,
        if (reason != null) 'reason': reason,
      });
      return Booking.fromJson(response['data'] as Map<String, dynamic>);
    } catch (e) {
      throw RequestFailure.from(e);
    }
  }
}

class BookingPage {
  const BookingPage(this.items, this.page, this.lastPage);
  final List<Booking> items;
  final int page, lastPage;
}
