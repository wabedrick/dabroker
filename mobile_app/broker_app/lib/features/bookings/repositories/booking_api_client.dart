import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

part 'booking_api_client.g.dart';

@RestApi()
abstract class BookingApiClient {
  factory BookingApiClient(Dio dio, {String baseUrl}) = _BookingApiClient;

  @POST('/bookings')
  Future<dynamic> createBookingRaw(@Body() Map<String, dynamic> body);

  @GET('/bookings')
  Future<dynamic> getMyBookingsRaw({@Query('page') int page = 1});

  @GET('/host/bookings')
  Future<dynamic> getHostBookingsRaw({@Query('page') int page = 1});

  @GET('/bookings/{id}')
  Future<dynamic> getBookingRaw(@Path('id') String id);

  @POST('/bookings/{id}/payment')
  Future<dynamic> openPaymentRaw(@Path('id') String id);

  @POST('/bookings/{id}/payment/verify')
  Future<dynamic> verifyPaymentRaw(@Path('id') String id);

  @POST('/bookings/{id}/arrival')
  Future<dynamic> confirmArrivalRaw(@Path('id') String id);

  @POST('/bookings/{id}/problem')
  Future<dynamic> reportProblemRaw(
    @Path('id') String id,
    @Body() Map<String, dynamic> body,
  );

  @GET('/marketplace/payout-account')
  Future<dynamic> getPayoutAccountRaw();

  @PUT('/marketplace/payout-account')
  Future<dynamic> savePayoutAccountRaw(@Body() Map<String, dynamic> body);

  @PUT('/bookings/{id}')
  Future<dynamic> updateBookingStatusRaw(
    @Path('id') String id,
    @Body() Map<String, dynamic> body,
  );
}
