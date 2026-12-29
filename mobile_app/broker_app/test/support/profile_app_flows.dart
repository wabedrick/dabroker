// Standalone profile workload: no flutter_test binding and no live API calls.
import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/theme/app_theme.dart';
import 'package:broker_app/core/widgets/marketplace_search.dart';
import 'package:broker_app/features/admin/screens/admin_dashboard_screen.dart';
import 'package:broker_app/features/admin/screens/admin_lodging_list_screen.dart';
import 'package:broker_app/features/admin/screens/admin_property_list_screen.dart';
import 'package:broker_app/features/admin/screens/admin_review_screen.dart';
import 'package:broker_app/features/admin/screens/moderation_logs_screen.dart';
import 'package:broker_app/features/admin/screens/user_management_screen.dart';
import 'package:broker_app/features/auctions/screens/create_auction_screen.dart';
import 'package:broker_app/features/auth/screens/reset_password_screen.dart';
import 'package:broker_app/features/bookings/screens/host_booking_list_screen.dart';
import 'package:broker_app/features/marketplace/screens/billing_history_screen.dart';
import 'package:broker_app/features/marketplace/screens/organizations_screen.dart';
import 'package:broker_app/features/marketplace/screens/owner_statistics_screen.dart';
import 'package:broker_app/features/marketplace/screens/subscriptions_screen.dart';
import 'package:broker_app/data/models/booking.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/auctions/screens/auction_list_screen.dart';
import 'package:broker_app/features/auth/screens/forgot_password_screen.dart';
import 'package:broker_app/features/bookings/screens/booking_detail_screen.dart';
import 'package:broker_app/app/router.dart';
import 'package:go_router/go_router.dart';
import 'package:broker_app/features/inquiries/screens/owner_inquiry_list_screen.dart';
import 'package:broker_app/features/lodgings/screens/add_lodging_screen.dart';
import 'package:broker_app/features/lodgings/screens/host_lodging_list_screen.dart';
import 'package:broker_app/features/marketplace/screens/owner_dashboard_screen.dart';
import 'package:broker_app/features/notifications/screens/notification_screen.dart';
import 'package:broker_app/features/profile/screens/edit_profile_screen.dart';
import 'package:broker_app/features/profile/screens/profile_screen.dart';
import 'package:broker_app/features/properties/screens/add_property_screen.dart';
import 'package:broker_app/features/properties/screens/compare_properties_screen.dart';
import 'package:broker_app/features/properties/screens/owner_property_list_screen.dart';
import 'package:broker_app/features/saved_listings/screens/saved_listings_screen.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/lodging_room.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/auth/screens/email_verification_screen.dart';
import 'package:broker_app/features/auth/screens/login_screen.dart';
import 'package:broker_app/features/auth/screens/register_screen.dart';
import 'package:broker_app/features/auth/screens/welcome_screen.dart';
import 'package:broker_app/features/auctions/screens/auction_detail_screen.dart';
import 'package:broker_app/features/bookings/screens/booking_list_screen.dart';
import 'package:broker_app/features/inquiries/screens/chat_screen.dart';
import 'package:broker_app/features/lodgings/screens/host_lodging_room_list_screen.dart';
import 'package:broker_app/features/lodgings/screens/lodging_detail_screen.dart';
import 'package:broker_app/features/lodgings/screens/lodging_list_screen.dart';
import 'package:broker_app/features/lodgings/screens/room_detail_screen.dart';
import 'package:broker_app/features/properties/screens/property_list_screen.dart';
import 'package:broker_app/features/properties/screens/property_detail_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/marketplace/subscription_fixtures.dart';

User _account({
  String status = 'active',
  List<String> roles = const ['host'],
}) => User(
  id: 1,
  name: 'Profile fixture',
  email: 'profile@example.invalid',
  preferredRole: roles.first,
  roles: roles,
  status: status,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth() : super(AuthState());
  bool rejectRegistration = true;
  void signedIn(bool value, {List<String> roles = const ['host']}) =>
      state = AuthState(
        user: value ? _account(roles: roles) : null,
        isAuthenticated: value,
      );
  Future<bool> _response(String message) async {
    state = state.copyWith(isLoading: true);
    await Future<void>.delayed(const Duration(milliseconds: 350));
    state = state.copyWith(isLoading: false, error: message);
    return false;
  }

  @override
  Future<bool> login({
    required String identifier,
    required String password,
    String? code,
    bool trustDevice = false,
  }) => _response('OTP_VERIFICATION_REQUIRED');
  @override
  Future<bool> register({
    required String name,
    required String email,
    String phone = '',
    String countryCode = '',
    required String password,
    required String passwordConfirmation,
    String? preferredRole,
    bool agreedToPolicies = false,
  }) async {
    if (rejectRegistration) {
      return _response('This email is already registered.');
    }
    state = AuthState(isLoading: true);
    await Future<void>.delayed(const Duration(milliseconds: 350));
    state = AuthState(user: _account(status: 'pending'));
    return true;
  }

  @override
  Future<bool> verifyOtp({
    required String identifier,
    required String otp,
    required String purpose,
  }) => _response('The code is invalid or expired.');
  @override
  Future<bool> resendOtp({
    required String identifier,
    required String purpose,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Client implements DioClient {
  @override
  final dio = Dio(BaseOptions(baseUrl: 'https://fixture.invalid'));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Exposes a provider [Ref] so the harness can build the app router.
final _refProvider = Provider<Ref>((ref) => ref);

class _Suite {
  final root = GlobalKey();
  GoRouter? _router;
  BuildContext get _context =>
      _router!.routerDelegate.navigatorKey.currentContext!;
  final auth = _Auth();
  final client = _Client();
  late ProviderContainer container;
  Ref get _routerRef => container.read(_refProvider);
  late HttpServer images;
  int errors = 0;
  int imagesServed = 0;
  final unsupported = <String>{};
  late List<Map<String, dynamic>> rooms;
  late Map<String, dynamic> lodging;
  late Map<String, dynamic> property;

  Future<void> initialize() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    runApp(
      const MaterialApp(
        home: Scaffold(body: Text('Preparing profile fixtures')),
      ),
    );
    // Encoded on the CPU: GPU readback (Picture.toImage) intermittently
    // hangs on this phone's OpenGL ES driver.
    final bytes = _fixturePhoto(2400, 1800);
    images = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    images.listen((request) async {
      imagesServed++;
      request.response.headers.contentType = ContentType('image', 'png');
      request.response.add(bytes);
      await request.response.close();
    });
    List<Map<String, dynamic>> media(int seed, [int count = 1]) =>
        List.generate(
          count,
          (i) => {
            'id': '$seed-$i',
            'url': 'http://127.0.0.1:${images.port}/$seed-$i.png',
          },
        );
    Map<String, dynamic> page(Map<String, dynamic> Function(int) row) => {
      'data': List.generate(30, row),
      'meta': {'current_page': 1, 'last_page': 1, 'total': 30, 'per_page': 30},
      'links': <String, dynamic>{},
    };
    rooms = List.generate(
      60,
      (i) => <String, dynamic>{
        'id': 'room-$i',
        'lodging_id': 'stay',
        'name': 'Garden suite $i',
        'price': '150000',
        'currency': 'UGX',
        'capacity': 3,
        'quantity': 4,
        'is_available': true,
        'room_type': 'suite',
        'bed_type': 'double',
        'features': ['wifi', 'private bathroom', 'balcony'],
        'description': 'A spacious garden room for a peaceful stay.',
        'media': media(i, i == 0 ? 8 : 1),
      },
    );
    property = {
      'id': 'property',
      'title': 'Kampala garden home',
      'type': 'house',
      'category': 'rent',
      'price': 800000,
      'currency': 'UGX',
      'city': 'Kampala',
      'status': 'approved',
      'description': 'A quiet home with gardens and road access.',
      'is_available': true,
      'is_favorited': false,
      'gallery': media(80, 8),
      'amenities': ['Parking', 'Garden'],
      'metadata': {'bedrooms': 3, 'bathrooms': 2},
      'owner': {'id': 2, 'name': 'Fixture owner', 'preferred_role': 'seller'},
    };
    lodging = {
      'id': 'stay',
      'title': 'Kampala garden lodge',
      'type': 'lodge',
      'price_per_night': 150000,
      'currency': 'UGX',
      'city': 'Kampala',
      'country': 'Uganda',
      'is_available': true,
      'host_id': 1,
      'total_rooms': 240,
      'max_guests': 3,
      'description': 'A quiet lodge with garden suites.',
      'amenities': ['wifi', 'parking'],
      'rooms': rooms,
      'media': media(81, 8),
      'host': {'id': 1, 'name': 'Fixture host'},
    };
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          final path = request.path;
          dynamic data;
          if (path == '/properties' || path == '/lodgings') {
            data = {
              'data': List.generate(
                60,
                (i) => path == '/properties'
                    ? {
                        ...property,
                        'id': 'property-$i',
                        'title': 'Garden home $i',
                        'gallery': media(i),
                      }
                    : {
                        ...lodging,
                        'id': 'stay-$i',
                        'title': 'Garden lodge $i',
                        'rooms': [],
                        'media': media(i),
                      },
              ),
              'meta': {
                'current_page': 1,
                'last_page': 1,
                'total': 60,
                'per_page': 60,
              },
              'links': <String, dynamic>{},
            };
          } else if (path == '/properties/promoted') {
            data = {'data': <dynamic>[]};
          } else if (path == '/notifications/counters') {
            data = {'data': <String, dynamic>{}};
          } else if (path == '/properties/property') {
            data = {'data': property};
          } else if (path == '/lodgings/stay') {
            data = {'data': lodging};
          } else if (path == '/host/lodgings/stay/rooms') {
            data = {'data': rooms};
          } else if (path == '/host/lodgings/stay/rooms/room-0' &&
              request.method == 'PUT') {
            final changes = Map<String, dynamic>.from(request.data as Map);
            if (changes['currency'] != 'UGX') {
              throw StateError('Room currency changed unexpectedly');
            }
            rooms[0] = {...rooms.first, ...changes};
            data = {'data': rooms.first};
          } else if (path == '/ratings') {
            data = {'data': <dynamic>[]};
          } else if (path == '/bookings' || path == '/host/bookings') {
            data = {
              'data': List.generate(
                60,
                (i) => {
                  'id': i,
                  'public_id': 'booking-$i',
                  'user_id': 1,
                  'lodging_id': 7,
                  'status': 'pending',
                  'check_in': '2027-01-10',
                  'check_out': '2027-01-12',
                  'guests_count': 2,
                  'rooms_count': 1,
                  'total_price': '300000',
                  'price_currency': 'UGX',
                  'lodging': {...lodging, 'rooms': [], 'media': []},
                  'lodging_room': rooms.first,
                  'user': _account().toJson(),
                },
              ),
              'meta': {'current_page': 1, 'last_page': 1},
            };
          } else if (path == '/inquiries/chat') {
            data = {
              'data': {
                'public_id': 'chat',
                'status': 'open',
                'message': 'A garden viewing',
                'created_at': DateTime(2026).toIso8601String(),
                'sender': {'id': 2, 'name': 'Fixture buyer'},
                'property': property,
                'messages': List.generate(
                  150,
                  (i) => {
                    'public_id': 'message-$i',
                    'sender_id': i.isEven ? 1 : 2,
                    'message':
                        'Garden viewing enquiry $i. Can we arrange a visit?',
                    'created_at': DateTime(
                      2026,
                      12,
                      14,
                      10,
                      i,
                    ).toIso8601String(),
                  },
                ),
              },
            };
          } else if (path == '/auctions/auction') {
            data = {
              'id': 1,
              'public_id': 'auction',
              'seller_id': 2,
              'status': 'active',
              'currency': 'UGX',
              'starting_price': '100000',
              'current_price': '150000',
              'minimum_next_bid': '151000',
              'bid_increment': '1000',
              'viewer_bid_status': 'outbid',
              'start_time': DateTime.now()
                  .subtract(const Duration(hours: 1))
                  .toIso8601String(),
              'end_time': DateTime.now()
                  .add(const Duration(hours: 1))
                  .toIso8601String(),
              'created_at': DateTime(2026).toIso8601String(),
              'property': property,
              'bids': List.generate(
                50,
                (i) => {
                  'id': i,
                  'public_id': 'bid-$i',
                  'amount': 150000 - i * 1000,
                  'created_at': DateTime(2026, 12, 14, 10, i).toIso8601String(),
                },
              ),
              'bid_count': 50,
            };
          } else if (path == '/favorites/properties' ||
              path == '/owner/properties') {
            data = page(
              (i) => {
                ...property,
                'id': 'property-$i',
                'title': 'Garden home $i',
                'gallery': media(i),
                'is_favorited': true,
              },
            );
          } else if (path == '/favorites/lodgings' ||
              path == '/host/lodgings') {
            data = page(
              (i) => {
                ...lodging,
                'id': 'stay-$i',
                'title': 'Garden lodge $i',
                'rooms': [],
                'media': media(i),
              },
            );
          } else if (path == '/inquiries' || path == '/owner/inquiries') {
            data = page(
              (i) => {
                'public_id': 'chat-$i',
                'status': 'open',
                'message': 'Is the garden home still available? $i',
                'created_at': DateTime(2026, 12, 14, 9, i).toIso8601String(),
                'sender': {'id': 2, 'name': 'Fixture buyer $i'},
                'property': {...property, 'id': 'property-$i'},
                'messages': [
                  {
                    'public_id': 'message-$i',
                    'sender_id': 2,
                    'message': 'Is the garden home still available? $i',
                    'created_at': DateTime(
                      2026,
                      12,
                      14,
                      9,
                      i,
                    ).toIso8601String(),
                  },
                ],
              },
            );
          } else if (path == '/auctions') {
            data = page(
              (i) => {
                'id': i,
                'public_id': 'auction-$i',
                'seller_id': 2,
                'status': 'active',
                'currency': 'UGX',
                'starting_price': '100000',
                'current_price': '150000',
                'minimum_next_bid': '151000',
                'bid_increment': '1000',
                'start_time': DateTime.now()
                    .subtract(const Duration(hours: 1))
                    .toIso8601String(),
                'end_time': DateTime.now()
                    .add(Duration(hours: 1 + i))
                    .toIso8601String(),
                'created_at': DateTime(2026).toIso8601String(),
                'property': {
                  ...property,
                  'id': 'property-$i',
                  'gallery': media(i),
                },
                'bid_count': i,
              },
            );
          } else if (path == '/notifications') {
            data = {
              'data': List.generate(
                30,
                (i) => {
                  'id': 'notification-$i',
                  'type': i.isEven ? 'booking.confirmed' : 'auction.outbid',
                  'title': i.isEven
                      ? 'Booking confirmed'
                      : 'You have been outbid',
                  'body':
                      'Garden lodge $i: your request was updated. Open it for details.',
                  'target': {'kind': 'booking', 'id': 'booking-$i'},
                  'read_at': i < 10 ? null : '2026-12-16T09:00:00Z',
                  'created_at': DateTime(2026, 12, 16, 9, i).toIso8601String(),
                },
              ),
              'meta': {'current_page': 1, 'last_page': 1, 'total': 30},
            };
          } else if (path == '/admin/dashboard/stats') {
            data = {
              'users': {'total': 1200, 'new_today': 14, 'brokers': 80},
              'properties': {
                'total': 640,
                'pending': 32,
                'approved': 590,
                'new_today': 6,
              },
              'lodgings': {
                'total': 210,
                'pending': 9,
                'approved': 196,
                'new_today': 2,
              },
            };
          } else if (path == '/admin/dashboard/analytics') {
            List<Map<String, dynamic>> days(int base) => List.generate(
              30,
              (i) => {
                'date': DateTime(
                  2026,
                  11,
                  17 + i,
                ).toIso8601String().split('T').first,
                'count': base + i % 7,
              },
            );
            data = {
              'users': {'total': 1200, 'daily_new': days(10)},
              'properties': {
                'pending': 32,
                'daily_new': days(4),
                'daily_approved': days(3),
              },
              'lodgings': {
                'pending': 9,
                'daily_new': days(1),
                'daily_approved': days(1),
              },
              'moderation': {'top_actions': <dynamic>[]},
            };
          } else if (path == '/admin/properties') {
            data = page(
              (i) => {
                ...property,
                'id': 'property-$i',
                'title': 'Garden home $i',
                'status': 'pending',
                'gallery': media(i),
              },
            );
          } else if (path == '/admin/lodgings') {
            data = page(
              (i) => {
                ...lodging,
                'id': 'stay-$i',
                'title': 'Garden lodge $i',
                'status': 'pending',
                'rooms': [],
                'media': media(i),
              },
            );
          } else if (path == '/admin/users') {
            data = page(
              (i) => {
                ..._account(roles: const ['seller']).toJson(),
                'id': 100 + i,
                'name': 'Marketplace member $i',
                'email': 'member$i@example.invalid',
              },
            );
          } else if (path == '/admin/moderation-logs') {
            data = page(
              (i) => {
                'id': i,
                'action': i.isEven ? 'property_approved' : 'lodging_rejected',
                'entity': {
                  'type': 'property',
                  'public_id': 'property-$i',
                  'internal_id': i,
                },
                'previous_status': 'pending',
                'new_status': i.isEven ? 'approved' : 'rejected',
                'reason': i.isEven ? null : 'Photos do not match the address',
                'old_values': {'status': 'pending'},
                'new_values': {'status': 'approved'},
                'meta': <String, dynamic>{},
                'performed_by': {
                  'id': 1,
                  'name': 'Fixture admin',
                  'preferred_role': 'admin',
                },
                'created_at': DateTime(2026, 12, 16, 9, i).toIso8601String(),
              },
            );
          } else if (path == '/admin/marketplace/verifications') {
            data = {
              'data': List.generate(
                20,
                (i) => {
                  'id': 'case-$i',
                  'kind': 'identity',
                  'status': 'pending',
                  'submitted_by': 50 + i,
                  'applicant': {
                    'id': 50 + i,
                    'name': 'Owner applicant $i',
                    'email': 'owner$i@example.invalid',
                  },
                  'documents': ['evidence-$i'],
                  'notes': 'Please verify my owner account.',
                },
              ),
              'last_page': 2,
            };
          } else if (path == '/marketplace/payments') {
            data = {
              'data': List.generate(
                30,
                (i) => {
                  'public_id': 'payment-$i',
                  'purpose': i.isEven ? 'subscription' : 'promotion',
                  'provider': 'mock',
                  'sandbox': true,
                  'can_cancel': false,
                  'amount_minor': 50000 + i * 1000,
                  'currency': 'UGX',
                  'currency_decimals': 0,
                  'refunded_minor': 0,
                  'status': i % 3 == 0 ? 'pending' : 'paid',
                  'refunds': <dynamic>[],
                },
              ),
              'last_page': 1,
            };
          } else if (path == '/owner/statistics') {
            data = {
              'current_page': 1,
              'last_page': 1,
              'data': List.generate(
                30,
                (i) => {
                  'id': 'property-$i',
                  'title': 'Garden home $i',
                  'status': 'approved',
                  'enquiries': 3 + i,
                  'saves': i,
                },
              ),
            };
          } else if (path == '/marketplace/organizations') {
            data = {
              'data': List.generate(
                12,
                (i) => {
                  'id': 'org-$i',
                  'legal_name': 'Garden Homes Ltd $i',
                  'can_list': i.isEven,
                },
              ),
            };
          } else if (path == '/marketplace/subscriptions') {
            data = {
              'last_page': 1,
              'data': List.generate(
                20,
                (i) => {
                  'public_id': 'subscription-$i',
                  'plan_name': i.isEven ? 'Owner Plus' : 'Owner Basic',
                  'country_code': 'UG',
                  'status': i == 0 ? 'active' : 'expired',
                  'can_cancel': i == 0,
                  'ends_at': DateTime(2027, 1, 1 + i).toIso8601String(),
                  'grace_ends_at': null,
                  'cancelled_at': null,
                },
              ),
            };
          } else if (path == '/photo-capabilities') {
            data = {'ordering': true};
          } else if (path == '/marketplace/verifications') {
            data = {
              'owner_verified': true,
              'data': <dynamic>[],
              'contact_verified': {'email': true},
            };
          } else if (path == '/marketplace/subscriptions/overview') {
            data = {'data': subscriptionOverviewJson()};
          } else if (path.endsWith('/availability')) {
            data = {'available_rooms': 4};
          } else {
            unsupported.add('${request.method} $path');
            handler.reject(
              DioException(
                requestOptions: request,
                type: DioExceptionType.connectionError,
              ),
            );
            return;
          }
          handler.resolve(
            Response(requestOptions: request, statusCode: 200, data: data),
          );
        },
      ),
    );
    container = ProviderContainer(
      overrides: [
        dioClientProvider.overrideWithValue(client),
        sharedPreferencesProvider.overrideWithValue(prefs),
        authStateProvider.overrideWith((ref) => auth),
      ],
    );
    FlutterError.onError = (details) {
      errors++;
      debugPrint('FLOW_ERROR ${details.exceptionAsString().split('\n').first}');
    };
  }

  List<T> widgets<T extends Widget>() {
    final found = <T>[];
    void visit(Element e) {
      if (e.widget is Offstage && (e.widget as Offstage).offstage) return;
      if (e.widget is T) found.add(e.widget as T);
      e.visitChildren(visit);
    }

    (_context as Element).visitChildren(visit);
    return found;
  }

  Future<void> type(int index, String text) async {
    final field = widgets<EditableText>()[index];
    field.focusNode.requestFocus();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    for (var i = 1; i <= text.length; i++) {
      field.controller.value = TextEditingValue(
        text: text.substring(0, i),
        selection: TextSelection.collapsed(offset: i),
      );
      field.onChanged?.call(field.controller.text);
      await Future<void>.delayed(const Duration(milliseconds: 70));
    }
  }

  Future<void> press(String text) async {
    String labels(Widget w) {
      if (w is Text) return w.data ?? '';
      if (w is RichText) return w.text.toPlainText();
      return '';
    }

    ButtonStyleButton? found;
    void visit(Element e) {
      if (e.widget is Offstage && (e.widget as Offstage).offstage) return;
      if (e.widget is ButtonStyleButton) {
        final button = e.widget as ButtonStyleButton;
        var matches = false;
        void descendants(Element child) {
          if (labels(child.widget) == text) matches = true;
          child.visitChildren(descendants);
        }

        e.visitChildren(descendants);
        if (matches) found = button;
      }
      e.visitChildren(visit);
    }

    (_context as Element).visitChildren(visit);
    if (found?.onPressed == null) {
      throw StateError('Enabled button missing: $text');
    }
    found!.onPressed!();
    await Future<void>.delayed(const Duration(milliseconds: 800));
  }

  Future<void> scroll({Axis axis = Axis.vertical, int steps = 12}) async {
    ScrollableState? target;
    void visit(Element e) {
      if (e.widget is Offstage && (e.widget as Offstage).offstage) return;
      if (e is StatefulElement && e.state is ScrollableState) {
        final s = e.state as ScrollableState;
        if (axisDirectionToAxis(s.widget.axisDirection) == axis &&
            s.position.maxScrollExtent > 0) {
          target ??= s;
        }
      }
      e.visitChildren(visit);
    }

    (_context as Element).visitChildren(visit);
    if (target == null) throw StateError('Scrollable content missing');
    for (var pass = 0; pass < 2; pass++) {
      if (pass == 1) debugPrint('FLOW_LAYERS ${jsonEncode(layerCensus())}');
      for (var i = 0; i < steps; i++) {
        final p = target!.position;
        await p.animateTo(
          (p.pixels + (pass == 0 ? 240 : -240)).clamp(0, p.maxScrollExtent),
          duration: const Duration(milliseconds: 180),
          curve: Curves.linear,
        );
      }
    }
  }

  /// Comma-separated scenario names to run; empty runs everything.
  static const _only = String.fromEnvironment('PROFILE_ONLY');

  /// Runs each selected scenario this many times (later passes get `_r2`…),
  /// separating first-use costs such as image decoding from steady state.
  static const _repeat = int.fromEnvironment('PROFILE_REPEAT', defaultValue: 1);

  /// Counts render objects that typically need offscreen passes, to attribute
  /// raster cost without debug-only layer dumps.
  Map<String, int> layerCensus() {
    final counts = <String, int>{};
    void add(String key) => counts[key] = (counts[key] ?? 0) + 1;
    void visit(RenderObject node) {
      switch (node) {
        case RenderOpacity(:final opacity) when opacity > 0 && opacity < 1:
          add('Opacity');
        case RenderAnimatedOpacity(:final opacity)
            when opacity.value > 0 && opacity.value < 1:
          add('AnimatedOpacity');
        case RenderShaderMask():
          add('ShaderMask');
        case RenderBackdropFilter():
          add('BackdropFilter');
        case RenderPhysicalModel(:final elevation) when elevation > 0:
          add('PhysicalModel');
        case RenderPhysicalShape(:final elevation) when elevation > 0:
          add('PhysicalShape');
        case RenderClipRRect() || RenderClipPath() || RenderClipOval():
          add('Clip:${node.runtimeType}');
        case PlatformViewRenderBox() || TextureBox():
          add('PlatformView');
        case RenderSliverOpacity(:final opacity)
            when opacity > 0 && opacity < 1:
          add('SliverOpacity');
        default:
          final type = node.runtimeType.toString();
          // The Android stretch overscroll effect adds an inactive image
          // filter to every scrollable; it is a layer only while overscrolling.
          if (type.contains('ColorFilter')) {
            add(type);
          }
      }
      node.visitChildren(visit);
    }

    final root = WidgetsBinding.instance.rootElement?.renderObject;
    if (root != null) visit(root);
    return counts;
  }

  /// Selects [value] in the dropdown whose label starts with [label], through
  /// its form field so validation sees the choice.
  Future<void> choose(String label, String value) async {
    FormFieldState<String>? field;
    void visit(Element e) {
      final widget = e.widget;
      if (field == null &&
          widget is DropdownButtonFormField<String> &&
          e is StatefulElement &&
          (widget.decoration.labelText ?? '').startsWith(label)) {
        field = e.state as FormFieldState<String>;
      }
      e.visitChildren(visit);
    }

    (_context as Element).visitChildren(visit);
    if (field == null) throw StateError('Dropdown missing: $label');
    field!.didChange(value);
    await Future<void>.delayed(const Duration(milliseconds: 400));
  }

  /// Scrolls when the screen has scrollable content; short screens are fine.
  Future<void> scrollIfAny() async {
    try {
      await scroll();
    } on StateError catch (error) {
      if (!'$error'.contains('Scrollable content missing')) rethrow;
      await Future<void>.delayed(const Duration(seconds: 2));
    }
  }

  Future<void> measure(
    String name,
    Widget screen,
    Future<void> Function() action, {
    bool signedIn = true,
    bool dark = false,
    List<String> roles = const ['host'],
    String? location,
  }) async {
    if (_only.isNotEmpty && !_only.split(',').contains(name)) return;
    for (var pass = 1; pass <= _repeat; pass++) {
      await _measureOnce(
        pass == 1 ? name : '${name}_r$pass',
        screen,
        action,
        signedIn: signedIn,
        dark: dark,
        roles: roles,
        location: location,
      );
    }
  }

  Future<void> _measureOnce(
    String name,
    Widget screen,
    Future<void> Function() action, {
    required bool signedIn,
    required bool dark,
    required List<String> roles,
    String? location,
  }) async {
    // Dispose prior routes/providers before mounting a fresh scenario.
    runApp(const SizedBox.shrink());
    await Future<void>.delayed(const Duration(milliseconds: 350));
    auth.signedIn(signedIn, roles: roles);
    final frames = <ui.FrameTiming>[];
    final beforeErrors = errors;
    final beforeImages = imagesServed;
    void collect(List<ui.FrameTiming> batch) => frames.addAll(batch);
    WidgetsBinding.instance.addTimingsCallback(collect);
    final task = developer.TimelineTask()..start('DaBroker profile $name');
    debugPrint('FLOW_START $name');
    String? failure;
    try {
      // Every flow runs on the real app router, so route navigation works.
      _router = buildAppRouter(
        _routerRef,
        initialLocation: location ?? '/scenario',
        waitForSession: false,
        extraRoutes: [
          GoRoute(
            path: '/scenario',
            builder: (context, state) => KeyedSubtree(key: root, child: screen),
          ),
        ],
      );
      runApp(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            routerConfig: _router!,
          ),
        ),
      );
      await Future<void>.delayed(const Duration(seconds: 2));
      await action();
      FocusManager.instance.primaryFocus?.unfocus();
      await Future<void>.delayed(const Duration(seconds: 1));
    } catch (error) {
      failure = error.toString();
    } finally {
      WidgetsBinding.instance.removeTimingsCallback(collect);
      task.finish();
    }
    if (frames.isEmpty) failure = 'No visible frames recorded';
    double p95(Iterable<Duration> values) {
      final samples = values.map((d) => d.inMicroseconds).toList()..sort();
      return samples.isEmpty
          ? 0
          : samples[((samples.length - 1) * .95).round()] / 1000;
    }

    debugPrint(
      'FLOW_PROFILE ${jsonEncode({'scenario': name, 'dark': dark, 'frames': frames.length, 'build_p95_ms': p95(frames.map((f) => f.buildDuration)), 'raster_p95_ms': p95(frames.map((f) => f.rasterDuration)), 'over_budget': frames.where((f) => f.buildDuration.inMicroseconds > 16667 || f.rasterDuration.inMicroseconds > 16667).length, 'rss_bytes': ProcessInfo.currentRss, 'image_cache_bytes': PaintingBinding.instance.imageCache.currentSizeBytes, 'images_served': imagesServed - beforeImages, 'errors': errors - beforeErrors, 'failure': failure})}',
    );
  }

  Future<void> run() async {
    await initialize();
    // Gives the host time to attach a VM timeline recorder.
    debugPrint('FLOW_READY');
    await Future<void>.delayed(const Duration(seconds: 12));
    for (final dark in [false, true]) {
      final theme = dark ? 'dark' : 'light';
      await measure(
        'landing_$theme',
        const WelcomeScreen(),
        () async {
          await press('Sign In');
          await type(0, 'profile@example.invalid');
          Navigator.of(_context).pop();
        },
        signedIn: false,
        dark: dark,
      );
      await measure(
        'login_$theme',
        const LoginScreen(),
        () async {
          await type(0, 'profile@example.invalid');
          await type(1, 'FixtureOnly123!');
          await scroll(steps: 2);
          await press('Sign In');
          if (widgets<EmailVerificationScreen>().isEmpty) {
            throw StateError('Login verification route missing');
          }
        },
        signedIn: false,
        dark: dark,
      );
      await measure(
        'registration_$theme',
        const RegisterScreen(),
        () async {
          await type(0, 'Profile tester');
          await type(1, 'profile@example.invalid');
          await type(3, 'FixtureOnly123!');
          await type(4, 'FixtureOnly123!');
          await scroll(steps: 4);
          widgets<Checkbox>().single.onChanged!(true);
          await Future<void>.delayed(const Duration(milliseconds: 250));
          await press('Create Account');
          auth.rejectRegistration = false;
          await press('Create Account');
          auth.rejectRegistration = true;
        },
        signedIn: false,
        dark: dark,
      );
      await measure(
        'verification_$theme',
        const EmailVerificationScreen(
          identifier: 'profile@example.invalid',
          purpose: 'registration',
        ),
        () async {
          for (var i = 0; i < 6; i++) {
            await type(i, '${i + 1}');
          }
          await press('Verify Email');
          await press('Resend Email');
        },
        signedIn: false,
        dark: dark,
      );
    }
    await measure('properties', const PropertyListScreen(), () => scroll());
    await measure('lodgings', const LodgingListScreen(), () => scroll());
    await measure(
      'property_details',
      const PropertyDetailScreen(propertyId: 'property'),
      () async {
        await scroll(axis: Axis.horizontal, steps: 8);
        await scroll();
      },
    );
    await measure(
      'lodging_rooms',
      const LodgingDetailScreen(lodgingId: 'stay'),
      () => scroll(steps: 24),
    );
    await measure(
      'room_details',
      RoomDetailScreen(room: LodgingRoom.fromJson(rooms.first)),
      () async {
        await scroll(axis: Axis.horizontal, steps: 10);
        await scroll(steps: 4);
      },
    );
    await measure(
      'manage_rooms',
      HostLodgingRoomListScreen(lodging: Lodging.fromJson(lodging)),
      () => scroll(),
    );
    await measure(
      'search',
      Scaffold(
        body: MarketplaceSearchSheet(
          isStay: true,
          initial: const MarketplaceSearchSelection(),
          locate: () async => null,
        ),
      ),
      () async {
        await type(0, 'Kampala garden lodge');
        await scroll(steps: 3);
      },
    );
    await measure(
      'messaging',
      const ChatScreen(inquiryId: 'chat', title: 'Fixture conversation'),
      () async {
        await scroll();
        await type(0, 'When is a viewing available?');
      },
    );
    await measure('bookings', const BookingListScreen(), () => scroll());
    await measure(
      'auctions',
      const AuctionDetailScreen(auctionPublicId: 'auction'),
      () => scroll(),
    );
    await measure(
      'room_editor',
      HostLodgingRoomListScreen(lodging: Lodging.fromJson(lodging)),
      () async {
        final edit = widgets<IconButton>().firstWhere(
          (b) => b.icon is Icon && (b.icon as Icon).icon == Icons.edit,
        );
        edit.onPressed!();
        await Future<void>.delayed(const Duration(milliseconds: 500));
        await type(1, '175000');
        await press('Save Changes');
        if (widgets<Dialog>().isNotEmpty || rooms.first['price'] != 175000) {
          throw StateError('Room update was not confirmed');
        }
      },
    );
    await measure('main_shell', const SizedBox(), location: '/', () async {
      final bar = widgets<NavigationBar>().single;
      for (final tab in [1, 2, 3, 0, 1, 0]) {
        bar.onDestinationSelected!(tab);
        await Future<void>.delayed(const Duration(milliseconds: 1200));
      }
    });
    await measure('profile', const ProfileScreen(), () => scroll(steps: 6));
    await measure('notifications', const NotificationScreen(), () async {
      await scrollIfAny();
    });
    await measure('saved_listings', const SavedListingsScreen(), scrollIfAny);
    await measure('owner_dashboard', const OwnerDashboardScreen(), scrollIfAny);
    await measure(
      'owner_properties',
      const OwnerPropertyListScreen(),
      scrollIfAny,
    );
    await measure('host_lodgings', const HostLodgingListScreen(), scrollIfAny);
    await measure('auction_list', const AuctionListScreen(), scrollIfAny);
    await measure(
      'owner_inquiries',
      const OwnerInquiryListScreen(),
      scrollIfAny,
    );
    await measure(
      'booking_detail',
      BookingDetailScreen(
        booking: Booking.fromJson({
          'id': 1,
          'public_id': 'booking-1',
          'user_id': 1,
          'lodging_id': 7,
          'status': 'pending',
          'check_in': '2027-01-10',
          'check_out': '2027-01-12',
          'guests_count': 2,
          'rooms_count': 1,
          'total_price': '300000',
          'price_currency': 'UGX',
          'lodging': {...lodging, 'rooms': []},
          'lodging_room': rooms.first,
          'user': _account().toJson(),
        }),
      ),
      scrollIfAny,
    );
    await measure(
      'compare',
      ComparePropertiesScreen(
        left: Property.fromJson(property),
        right: Property.fromJson({
          ...property,
          'id': 'property-2',
          'title': 'Entebbe lake view',
        }),
      ),
      scrollIfAny,
    );
    await measure('add_property', const AddPropertyScreen(), () async {
      await press('Next');
      await type(0, 'Kampala');
      await type(1, 'Plot 12, Garden Road');
      await scrollIfAny();
    });
    await measure('add_lodging', const AddLodgingScreen(), () async {
      await choose('Property Type', 'lodge');
      await press('Next');
      await type(0, 'Uganda');
      await type(1, 'Kampala');
      await scrollIfAny();
    });
    await measure(
      'edit_profile',
      EditProfileScreen(user: _account()),
      () => type(0, 'Profile fixture updated'),
    );
    await measure(
      'forgot_password',
      const ForgotPasswordScreen(),
      () => type(0, 'profile@example.invalid'),
      signedIn: false,
    );
    // Activity is the first Notifications tab.
    await measure('notifications_activity', const NotificationScreen(), scroll);
    await measure('host_reservations', const HostBookingListScreen(), scroll);
    await measure(
      'owner_statistics',
      const OwnerStatisticsScreen(country: 'UG'),
      scrollIfAny,
      roles: const ['seller'],
    );
    await measure(
      'billing_history',
      const BillingHistoryScreen(),
      scrollIfAny,
      roles: const ['seller'],
    );
    await measure(
      'subscriptions',
      const SubscriptionsScreen(),
      scrollIfAny,
      roles: const ['seller'],
    );
    await measure(
      'organizations',
      const OrganizationsScreen(),
      scrollIfAny,
      roles: const ['seller'],
    );
    await measure(
      'create_auction',
      CreateAuctionScreen(property: Property.fromJson(property)),
      () async {
        await type(0, '100000');
        await scrollIfAny();
      },
      roles: const ['seller'],
    );
    await measure(
      'reset_password',
      const ResetPasswordScreen(
        identifier: 'profile@example.invalid',
        otp: '123456',
      ),
      () async {
        await type(0, 'FixtureOnly123!');
        await type(1, 'FixtureOnly123!');
      },
      signedIn: false,
    );
    const admin = ['admin'];
    await measure(
      'admin_dashboard',
      const AdminDashboardScreen(),
      scrollIfAny,
      roles: admin,
    );
    await measure(
      'admin_properties',
      const AdminPropertyListScreen(),
      scrollIfAny,
      roles: admin,
    );
    await measure(
      'admin_lodgings',
      const AdminLodgingListScreen(),
      scrollIfAny,
      roles: admin,
    );
    await measure(
      'admin_users',
      const UserManagementScreen(),
      scrollIfAny,
      roles: admin,
    );
    await measure(
      'moderation_logs',
      const ModerationLogsScreen(),
      scrollIfAny,
      roles: admin,
    );
    await measure(
      'admin_review',
      const AdminReviewScreen(),
      scrollIfAny,
      roles: admin,
    );
    debugPrint(
      'FLOW_DONE ${jsonEncode({'errors': errors, 'unsupported': unsupported.toList()})}',
    );
    runApp(
      const MaterialApp(
        home: Scaffold(body: Center(child: Text('Profile suite complete'))),
      ),
    );
    container.dispose();
    await images.close(force: true);
  }
}

/// A green photo with an amber disc, encoded as an RGB PNG.
Uint8List _fixturePhoto(int width, int height) {
  final crcTable = List<int>.generate(256, (n) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? 0xedb88320 ^ (c >> 1) : c >> 1;
    }
    return c;
  });
  int crc(List<int> data) {
    var c = 0xffffffff;
    for (final b in data) {
      c = crcTable[(c ^ b) & 0xff] ^ (c >> 8);
    }
    return c ^ 0xffffffff;
  }

  final out = BytesBuilder();
  void chunk(String type, List<int> data) {
    final body = [...ascii.encode(type), ...data];
    out
      ..add((ByteData(4)..setUint32(0, data.length)).buffer.asUint8List())
      ..add(body)
      ..add((ByteData(4)..setUint32(0, crc(body))).buffer.asUint8List());
  }

  final header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // bit depth
    ..setUint8(9, 2); // RGB
  final rows = Uint8List((width * 3 + 1) * height);
  var i = 0;
  for (var y = 0; y < height; y++) {
    rows[i++] = 0; // no filter
    for (var x = 0; x < width; x++) {
      final dx = x - width / 2, dy = y - height / 2;
      final disc = dx * dx + dy * dy < 650 * 650;
      rows[i++] = disc ? 0xff : 0x07;
      rows[i++] = disc ? 0xc1 : 0x5e;
      rows[i++] = disc ? 0x07 : 0x4b;
    }
  }
  out.add(const [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  chunk('IHDR', header.buffer.asUint8List());
  chunk('IDAT', ZLibCodec(level: 6).encode(rows));
  chunk('IEND', const []);
  return out.toBytes();
}

Future<void> profileAppFlows() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kProfileMode) throw StateError('This workload requires profile mode.');
  // Per-widget build events for attribution; this adds overhead, so compare
  // timings only between runs with the same setting.
  if (const bool.fromEnvironment('PROFILE_BUILDS')) {
    debugProfileBuildsEnabled = true;
  }
  await _Suite().run();
}
