import 'package:broker_app/core/errors/request_failure.dart';
import 'package:broker_app/core/api/api_endpoints.dart';
import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/features/notifications/models/notification_counters.dart';
import 'package:broker_app/features/notifications/models/notification_item.dart';

class NotificationRepository {
  NotificationRepository(this._client);

  final DioClient _client;

  Future<void> registerDeviceToken(String token) async {
    await _client.dio.post(
      '/notifications/device-token',
      data: {'device_token': token},
    );
  }

  Future<NotificationCounters> fetchCounters() async {
    try {
      final response = await _client.dio.get(
        ApiEndpoints.notificationsCounters,
      );
      final data = response.data;
      if (data is Map<String, dynamic>) {
        final payload = data['data'];
        if (payload is Map<String, dynamic>) {
          return NotificationCounters.fromJson(payload);
        }
        return NotificationCounters.fromJson(data);
      }
      throw const FormatException('Invalid counters payload');
    } catch (error) {
      throw RequestFailure.from(error);
    }
  }

  Future<List<NotificationItem>> fetchNotifications(
    NotificationCategory category,
  ) async {
    try {
      final String endpoint = switch (category) {
        NotificationCategory.inquiries => ApiEndpoints.inquiries,
        NotificationCategory.receivedInquiries => ApiEndpoints.ownerInquiries,
        NotificationCategory.favorites => ApiEndpoints.favoriteProperties,
        NotificationCategory.interestedBuyers =>
          ApiEndpoints.ownerInterestedBuyers,
        NotificationCategory.bookings => ApiEndpoints.bookings,
        NotificationCategory.reservations => ApiEndpoints.hostBookings,
      };

      final response = await _client.dio.get(
        endpoint,
        queryParameters: category == NotificationCategory.reservations
            ? const {'view': 'notifications'}
            : null,
      );
      final payload = _extractList(response.data);
      return payload
          .map(
            (raw) => NotificationItem.fromJson(
              raw as Map<String, dynamic>,
              category,
            ),
          )
          .toList(growable: false);
    } catch (error) {
      throw RequestFailure.from(error);
    }
  }

  Future<void> approveBooking(String bookingId) async {
    try {
      await _client.dio.post(ApiEndpoints.hostBookingApprove(bookingId));
    } catch (error) {
      throw RequestFailure.from(error);
    }
  }

  Future<void> rejectBooking(String bookingId, String reason) async {
    try {
      await _client.dio.post(
        ApiEndpoints.hostBookingReject(bookingId),
        data: {'reason': reason},
      );
    } catch (error) {
      throw RequestFailure.from(error);
    }
  }

  List<dynamic> _extractList(dynamic data) {
    if (data is List) return data;
    if (data is Map<String, dynamic>) {
      final list = data['data'] ?? data['items'];
      if (list is List) return list;
    }
    throw const FormatException(
      'Could not read the notification list. Please refresh and try again.',
    );
  }
}
