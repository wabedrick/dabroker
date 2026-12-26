import 'dart:async';
import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/data/models/booking.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/bookings/screens/booking_detail_screen.dart';
import 'package:broker_app/features/bookings/screens/booking_list_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:broker_app/features/auth/screens/welcome_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/routed_app.dart';

User account(int id) => User(
  id: id,
  name: id == 1 ? 'Host' : 'Guest',
  email: 'demo$id@example.test',
  preferredRole: id == 1 ? 'host' : 'buyer',
  roles: [id == 1 ? 'host' : 'buyer'],
  status: 'active',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

class Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  Auth() : super(AuthState(user: account(2), isAuthenticated: true));
  void change(int? id) => state = AuthState(
    user: id == null ? null : account(id),
    isAuthenticated: id != null,
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class Client implements DioClient {
  @override
  final Dio dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> row({
  String id = 'booking-1',
  String status = 'pending',
  String stay = 'stay',
}) => {
  'id': 1,
  'public_id': id,
  'user_id': 2,
  'lodging_id': 7,
  'status': status,
  if (status == 'cancelled') 'cancellation_reason': 'Plumbing repairs',
  'check_in': '2027-01-10',
  'check_out': '2027-01-12',
  'guests_count': 2,
  'rooms_count': 1,
  'total_price': '123.75',
  'price_currency': 'USD',
  'notes': 'Late arrival',
  'lodging': <String, dynamic>{
    'id': stay,
    'host_id': 1,
    'title': 'A peaceful Kampala stay',
    'currency': 'UGX',
    'host': <String, dynamic>{'id': 1, 'name': 'Host'},
  },
  'lodging_room': <String, dynamic>{
    'id': 'room-1',
    'name': 'Garden suite',
    'price': '50000',
    'currency': 'UGX',
  },
  'user': account(2).toJson(),
};

void main() {
  late Client client;
  late Auth auth;
  late List<RequestOptions> requests;
  var status = 'pending',
      fail = false,
      failUpdate = false,
      firstOtherStay = false;
  Completer<void>? holdUpdate;
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    client = Client();
    auth = Auth();
    requests = [];
    status = 'pending';
    fail = false;
    failUpdate = false;
    firstOtherStay = false;
    holdUpdate = null;
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          requests.add(options);
          if (fail || (options.method == 'PUT' && failUpdate)) {
            handler.reject(
              DioException(
                requestOptions: options,
                response: Response(
                  requestOptions: options,
                  statusCode: 409,
                  data: {
                    'message': 'Not enough rooms available for selected dates.',
                  },
                ),
                type: DioExceptionType.badResponse,
              ),
            );
            return;
          }
          final list =
              options.path == '/bookings' || options.path == '/host/bookings';
          if (options.method == 'PUT') {
            if (holdUpdate != null) await holdUpdate!.future;
            status = options.data['status'] as String;
          }
          final page = options.queryParameters['page'] ?? 1;
          final data = row(
            id: list ? 'booking-$page' : options.path.split('/').last,
            status: status,
            stay: firstOtherStay && page == 1 && list ? 'other' : 'stay',
          );
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: list
                  ? {
                      'data': [data],
                      'meta': {'current_page': page, 'last_page': 2},
                    }
                  : {'data': data},
            ),
          );
        },
      ),
    );
  });
  Future<void> open(
    WidgetTester tester,
    Widget screen, {
    int actor = 2,
    Brightness brightness = Brightness.light,
    double scale = 1,
  }) async {
    auth.change(actor);
    tester.view.physicalSize = const Size(360, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          startRouterAt(screen),
          authStateProvider.overrideWith((_) => auth),
          dioClientProvider.overrideWithValue(client),
        ],
        child: RoutedTestApp(
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.teal,
              brightness: brightness,
            ),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'filtered host reservations can reach matching bookings on later pages',
    (tester) async {
      firstOtherStay = true;
      await open(
        tester,
        const BookingListScreen(
          isHost: true,
          lodgingId: 'stay',
          lodgingTitle: 'My stay',
        ),
        actor: 1,
      );
      expect(find.text('No reservations yet'), findsNothing);
      expect(
        find.text('No matching reservations on these pages'),
        findsOneWidget,
      );
      await tester.tap(find.text('Load more reservations'));
      await tester.pumpAndSettle();
      expect(find.text('A peaceful Kampala stay'), findsOneWidget);
      expect(
        requests.where((r) => r.queryParameters['page'] == 2).single.path,
        '/host/bookings',
      );
    },
  );
  testWidgets(
    'failed refresh keeps bookings and account changes clear the list',
    (tester) async {
      await open(tester, const BookingListScreen());
      fail = true;
      await tester.tap(find.byTooltip('Refresh bookings'));
      await tester.pumpAndSettle();
      expect(find.text('USD 123.75'), findsOneWidget);
      expect(
        find.textContaining('previous bookings are still here'),
        findsOneWidget,
      );
      auth.change(null);
      await tester.pumpAndSettle();
      expect(find.text('USD 123.75'), findsNothing);
      // Signing out returns to Welcome (router policy) with nothing behind.
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.byType(BookingListScreen), findsNothing);
    },
  );
  testWidgets(
    'guest contact never offers the guest own email and displays the booked room',
    (tester) async {
      await open(tester, BookingDetailScreen(booking: Booking.fromJson(row())));
      expect(find.text('Room: Garden suite'), findsOneWidget);
      await tester.ensureVisible(find.byTooltip('Contact host'));
      await tester.tap(find.byTooltip('Contact host'));
      await tester.pumpAndSettle();
      expect(find.text('Chat in App'), findsOneWidget);
      expect(find.text('demo2@example.test'), findsNothing);
    },
  );
  testWidgets(
    'fresh cancelled status removes actions from a stale pending snapshot',
    (tester) async {
      status = 'cancelled';
      await open(
        tester,
        BookingDetailScreen(booking: Booking.fromJson(row()), isHost: true),
        actor: 1,
      );
      expect(find.text('CANCELLED'), findsOneWidget);
      expect(
        find.textContaining(RegExp('cancelled', caseSensitive: false)),
        findsOneWidget,
      );
      expect(find.text('Plumbing repairs'), findsOneWidget);
      expect(find.text('Confirmed'), findsNothing);
      expect(find.text('Confirm Booking'), findsNothing);
      expect(find.text('Reject Booking'), findsNothing);
    },
  );
  testWidgets('a host route hint cannot expose host actions to a guest', (
    tester,
  ) async {
    await open(
      tester,
      BookingDetailScreen(booking: Booking.fromJson(row()), isHost: true),
    );
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -1800),
    );
    await tester.pumpAndSettle();
    expect(find.text('Confirm Booking'), findsNothing);
    expect(find.text('Reject Booking'), findsNothing);
    expect(find.text('Cancel Booking'), findsOneWidget);
  });
  testWidgets(
    'host confirmation reviews fresh dates and guards duplicate submissions',
    (tester) async {
      await open(tester, const BookingListScreen(isHost: true), actor: 1);
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(find.text('Confirm reservation?'), findsOneWidget);
      expect(requests.where((r) => r.method == 'PUT'), isEmpty);
      holdUpdate = Completer<void>();
      await tester.tap(find.text('Confirm reservation'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(requests.where((r) => r.method == 'PUT').length, 1);
      holdUpdate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('confirmed'), findsOneWidget);
      expect(find.text('Reject'), findsNothing);
    },
  );
  testWidgets(
    'cancellation remains reversible until confirmation and conflict is retryable',
    (tester) async {
      await open(tester, BookingDetailScreen(booking: Booking.fromJson(row())));
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -1800),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel Booking'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep Booking'));
      await tester.pumpAndSettle();
      expect(requests.where((r) => r.method == 'PUT'), isEmpty);
      await tester.tap(find.text('Cancel Booking'));
      await tester.pumpAndSettle();
      failUpdate = true;
      await tester.tap(find.text('Yes, Cancel'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Not enough rooms'), findsOneWidget);
      expect(status, 'pending');
    },
  );
  testWidgets(
    'account switch during review hides the previous reservation and prevents submission',
    (tester) async {
      await open(tester, BookingDetailScreen(booking: Booking.fromJson(row())));
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -1800),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel Booking'));
      await tester.pumpAndSettle();
      auth.change(3);
      await tester.pumpAndSettle();
      expect(find.text('Account changed'), findsOneWidget);
      expect(find.text('A peaceful Kampala stay'), findsNothing);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(requests.where((r) => r.method == 'PUT'), isEmpty);
    },
  );
  testWidgets(
    'returning from details refreshes a reservation changed elsewhere',
    (tester) async {
      await open(tester, const BookingListScreen());
      status = 'cancelled';
      await tester.tap(find.text('A peaceful Kampala stay'));
      await tester.pumpAndSettle();
      expect(find.text('CANCELLED'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('cancelled'), findsOneWidget);
      expect(find.text('pending'), findsNothing);
    },
  );
  for (final brightness in Brightness.values) {
    testWidgets('reservation details fit enlarged text in $brightness', (
      tester,
    ) async {
      final data = row();
      data['user'] = account(2).copyWith(name: '').toJson();
      await open(
        tester,
        BookingDetailScreen(booking: Booking.fromJson(data), isHost: true),
        actor: 1,
        brightness: brightness,
        scale: 2,
      );
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -2200),
      );
      await tester.pumpAndSettle();
      expect(find.text('USD 123.75'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
